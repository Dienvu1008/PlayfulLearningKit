# Scoring model and its rationale

This describes what the kit computes and why. **It has not been validated by educators**, and nothing here claims that these rules improve learning. Educators and the consumer app's designers should review the rules before use with children.

## Two separate numbers

| Number | Meaning | Inputs |
|--------|---------|--------|
| Activity score (0 to 100) | How well this activity went | `completed`, `accuracy`, `difficulty` |
| XP | Long-term participation and progress | XP rules: participation, completion, improvement, persistence |

Speed and duration are never inputs. XP is never negative and never decreases (config with negative values is rejected).

## Activity score (default `ScoringConfig`)

| Part | Points |
|------|--------|
| Completed | 40 |
| Accuracy | `accuracy × 40`, also for incomplete attempts |
| Difficulty (only when completed) | easy 0, medium 5, hard 10 |
| Effort (attempts) | **0 by default** (was 10 before Phase 09) |

**Why the attempts bonus was removed from the score.** With a +10 bonus for two or more attempts, the same perfect result scored 80 on the first try and 90 on a retry. The score then rewarded taking more attempts rather than the result, and gave a reason to restart an activity on purpose. Persistence is still rewarded, but through a small capped XP rule (below), so it never outweighs doing well. Packs can still set `effort_points`; the docs discourage it.

Higher difficulty adds points only when completed, so a hard activity is not a shortcut to a high score. A completed hard activity at 60% accuracy (74) scores below a completed easy one at 100% (80). That is intentional: the score describes the result, and XP rewards the attempt.

## XP rules in the demo pack

| Rule | XP | Condition | Daily cap per activity |
|------|----|-----------|------------------------|
| participation | 10 | any event, including wrong or unfinished | 3 |
| completion | 5 + 20% of score | completed | none |
| improvement | 5 | score better than this activity's best so far | 1 |
| persistence | 3 | completed with `attempts ≥ 2` | 1 |

Wrong answers still earn participation XP, so effort counts even when the answer is wrong.

**Why the caps.** Without a cap, opening and abandoning an activity repeatedly earned 10 XP each time. That rewards prolonging use, which the project's design principles forbid. `max_per_activity_per_day` limits how often a rule awards XP for the same activity on the same day. The count is stored with the profile, is updated in the same transaction as the event, and does not move on replays. A different activity, or the next day, earns again.

Completion XP is not capped: finishing an activity is real work. Completion is still bounded by how often the consumer app offers activities.

## Days

`days.active` counts distinct calendar days with at least one event. It never decreases, so there is no streak to lose and missing a day costs nothing. Apps should send the child's local date as `local_date` (`report(localDate: PlayfulEvent.localDateOf(DateTime.now()))`). Without it the UTC date is used, which in Vietnam (UTC+7) starts a new day at 07:00. `local_date` must be a real date within one day of `occurred_at`, otherwise the event is rejected.

## Rewards and achievements

- Every grant has a unique key per profile, so it happens at most once (`rule:id`, `ach:id`, `collection:id`), or once per event for repeatable rules.
- An achievement unlocks exactly once, at the first event where its counter reaches the threshold. Its rewards come through the same grant path.
- Rewards are fixed by rules; there is no randomness. Rarity is a display label only.
- An achievement added in a later pack version is evaluated at the profile's next event.

## Evidence

`packages/playful_kit/test/scoring_audit_test.dart` runs these invariants against the real demo rules:

- Score does not change with attempts.
- Wrong answers earn participation XP.
- Higher accuracy never earns less XP.
- Participation farming is capped, and caps reset per activity and per day.
- Persistence never beats a first-try success by more than its 3 XP.
- Replays use no cap slot.
- Speed changes nothing.
- XP is monotonic over 150 random events, the ledger sums to the balance, and no grant key repeats.
- `local_date` decides days; missing days never lower the count; impossible dates are rejected.
- Achievements unlock once.

Run against the pre-Phase-09 rules, 4 of these tests fail, which confirms they detect the problems they target.
