import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:playful_kit/playful_kit.dart';

import 'scope.dart';
import 'widgets.dart';

/// Child-readable explanation of an [EquipRejection].
String rejectionMessage(EquipRejection r, {String? character}) {
  final who = character ?? 'This friend';
  return switch (r) {
    EquipRejection.unknownCharacter => 'We could not find this friend.',
    EquipRejection.characterNotOwned => 'Unlock this friend first.',
    EquipRejection.unknownItem => 'We could not find this item.',
    EquipRejection.itemNotOwned => 'You have not found this item yet.',
    EquipRejection.notWearable => 'This item cannot be worn.',
    EquipRejection.slotUnsupported => '$who has no place to wear this.',
    EquipRejection.bodyTypeMismatch => 'This does not fit $who.',
    EquipRejection.exclusiveToOtherCharacter =>
      'This belongs to another friend.',
  };
}

/// Draws a character with its worn items, optionally playing an animation.
///
/// Animations are presets (bounce, wiggle, spin, pulse), so no per-character
/// animation assets are needed. With reduced motion the character stays still.
class CharacterAvatar extends StatefulWidget {
  /// Creates an avatar.
  const CharacterAvatar({
    super.key,
    required this.character,
    this.size = 220,
    this.animation = CharacterAnimation.still,
  });

  /// Character and outfit to draw.
  final CharacterView character;

  /// Square size.
  final double size;

  /// Animation to play. Change the value (or give the widget a new key) to
  /// restart playback.
  final CharacterAnimation animation;

  @override
  State<CharacterAvatar> createState() => _CharacterAvatarState();
}

class _CharacterAvatarState extends State<CharacterAvatar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _start();
  }

  @override
  void didUpdateWidget(CharacterAvatar old) {
    super.didUpdateWidget(old);
    if (old.animation != widget.animation) _start();
  }

  void _start() {
    final a = widget.animation;
    final reduce = PlayfulScope.of(context).motionReduced(context);
    _c.stop();
    _c.value = 0;
    if (reduce || a.preset == 'none') return;
    _c.duration = Duration(milliseconds: a.durationMs.clamp(100, 10000));
    if (a.loop) {
      _c.repeat();
    } else {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _transform(double t, Widget child) {
    switch (widget.animation.preset) {
      case 'bounce':
        return Transform.translate(
          offset: Offset(0, -widget.size * 0.08 * math.sin(math.pi * t).abs()),
          child: child,
        );
      case 'wiggle':
        return Transform.rotate(
          angle: 0.1 * math.sin(2 * math.pi * 3 * t) * (1 - t * 0.5),
          child: child,
        );
      case 'spin':
        return Transform.rotate(
          angle: 2 * math.pi * Curves.easeInOut.transform(t),
          child: child,
        );
      case 'pulse':
        return Transform.scale(
          scale: 1 + 0.03 * math.sin(2 * math.pi * t),
          child: child,
        );
      default:
        return child;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = PlayfulScope.of(context);
    final catalog = scope.kit.catalog;
    final def = widget.character.definition;
    final layers = <(int, String)>[(0, def.baseAssetId)];
    for (final item in widget.character.equipped.values) {
      final spec = EquipSpec.of(item);
      if (spec?.overlayAssetId != null) {
        layers.add((spec!.z, spec.overlayAssetId!));
      }
    }
    layers.sort((a, b) => a.$1.compareTo(b.$1));
    final stack = SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(
        children: [
          for (final (_, id) in layers)
            if (catalog.asset(id) != null)
              Positioned.fill(
                child: scope.resolver.image(
                  context,
                  catalog.asset(id)!,
                  width: widget.size,
                  height: widget.size,
                  semanticLabel: id == def.baseAssetId ? def.name : null,
                ),
              ),
        ],
      ),
    );
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) => _transform(_c.value, child!),
      child: Semantics(
        label:
            '${def.name}${widget.character.equipped.isEmpty ? '' : ', wearing ${widget.character.equipped.values.map((i) => i.name).join(', ')}'}',
        child: ExcludeSemantics(child: stack),
      ),
    );
  }
}

class _FriendsData {
  _FriendsData(this.statuses, this.active, this.owned, this.wearables);
  final List<CharacterStatus> statuses;
  final CharacterView? active;
  final List<InventoryItem> owned;
  final List<ItemDefinition> wearables;
}

Future<_FriendsData> _load(PlayfulLearningKit kit, String profileId) async {
  final active = await kit.characters.active(profileId);
  return _FriendsData(
    await kit.characters.list(profileId),
    active,
    await kit.inventory.list(profileId),
    active == null
        ? const []
        : await kit.characters.wearables(profileId, active.definition.id),
  );
}

/// Pick a friend and dress them. All rules come from the kit.
class CharactersPage extends StatefulWidget {
  /// Creates the page.
  const CharactersPage({super.key});

  @override
  State<CharactersPage> createState() => _CharactersPageState();
}

class _CharactersPageState extends State<CharactersPage> {
  CharacterAnimation _anim = CharacterAnimation.still;
  var _nonce = 0;
  String? _message;

  void _play(PlayfulLearningKit kit, String characterId, String name) {
    setState(() {
      _anim = kit.characters.animation(characterId, name);
      _nonce++;
    });
  }

  @override
  Widget build(BuildContext context) => KitQuery<_FriendsData>(
    query: _load,
    builder: (context, data) {
      final scope = PlayfulScope.of(context);
      final kit = scope.kit;
      final active = data.active;
      if (active == null) {
        return const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('Keep learning to meet your first friend!'),
          ),
        );
      }
      final def = active.definition;
      final theme = Theme.of(context);
      final ownedWearables = [
        for (final i in data.owned)
          if (EquipSpec.of(i.definition) != null) i.definition,
      ];
      final fits = {for (final w in data.wearables) w.id};
      return LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth > 760;
          final stage = Column(
            children: [
              Expanded(
                child: Center(
                  child: GestureDetector(
                    onTap: () => _play(kit, def.id, 'wave'),
                    child: CharacterAvatar(
                      key: ValueKey('${def.id}#$_nonce'),
                      character: active,
                      size: math.min(
                        300,
                        math.min(box.maxWidth, box.maxHeight * 0.6),
                      ),
                      animation: _anim,
                    ),
                  ),
                ),
              ),
              Text(def.name, style: theme.textTheme.headlineSmall),
              Text(def.description),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final n in const ['wave', 'celebrate', 'dance', 'play'])
                    ActionChip(
                      label: Text(n),
                      onPressed: () => _play(kit, def.id, n),
                    ),
                ],
              ),
              const SizedBox(height: 8),
            ],
          );
          final wardrobe = ListView(
            padding: const EdgeInsets.all(12),
            children: [
              SizedBox(
                height: 96,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final s in data.statuses)
                      _FriendCard(status: s, active: s.definition.id == def.id),
                  ],
                ),
              ),
              const Divider(),
              Text('Wardrobe', style: theme.textTheme.titleLarge),
              if (_message != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    _message!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              for (final slot in def.slots)
                _SlotRow(
                  slot: slot,
                  character: active,
                  candidates: [
                    for (final w in ownedWearables)
                      if (EquipSpec.of(w)!.slot == slot && fits.contains(w.id))
                        w,
                  ],
                  onChange: (msg) => setState(() => _message = msg),
                ),
              if (ownedWearables.any((w) => !fits.contains(w.id))) ...[
                const SizedBox(height: 12),
                Text(
                  "${def.name} can't wear these",
                  style: theme.textTheme.titleMedium,
                ),
                for (final w in ownedWearables.where(
                  (w) => !fits.contains(w.id),
                ))
                  ListTile(
                    leading: SizedBox(
                      width: 40,
                      height: 40,
                      child: ItemImage(item: w, locked: true),
                    ),
                    title: Text(w.name),
                    subtitle: Text(
                      rejectionMessage(
                        kit.characters.fit(def.id, w.id)!,
                        character: def.name,
                      ),
                    ),
                  ),
              ],
            ],
          );
          return wide
              ? Row(
                  children: [
                    Expanded(child: stage),
                    Expanded(child: wardrobe),
                  ],
                )
              : Column(
                  children: [
                    Expanded(flex: 5, child: stage),
                    Expanded(flex: 6, child: wardrobe),
                  ],
                );
        },
      );
    },
  );
}

class _FriendCard extends StatelessWidget {
  const _FriendCard({required this.status, required this.active});
  final CharacterStatus status;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final scope = PlayfulScope.of(context);
    final def = status.definition;
    final asset = scope.kit.catalog.asset(
      def.previewAssetId ?? def.baseAssetId,
    );
    return Semantics(
      button: status.owned,
      selected: active,
      label: status.owned ? def.name : 'Locked friend',
      child: Card(
        color: active ? Theme.of(context).colorScheme.primaryContainer : null,
        child: InkWell(
          onTap: status.owned
              ? () => scope.kit.characters.select(scope.profileId, def.id)
              : null,
          child: SizedBox(
            width: 88,
            child: Column(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: asset == null
                        ? const Icon(Icons.pets)
                        : status.owned
                        ? scope.resolver.image(context, asset)
                        : ColorFiltered(
                            colorFilter: const ColorFilter.mode(
                              Color(0xFF8A8FA3),
                              BlendMode.srcATop,
                            ),
                            child: Opacity(
                              opacity: .45,
                              child: scope.resolver.image(context, asset),
                            ),
                          ),
                  ),
                ),
                Text(
                  status.owned ? def.name : '???',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SlotRow extends StatelessWidget {
  const _SlotRow({
    required this.slot,
    required this.character,
    required this.candidates,
    required this.onChange,
  });
  final String slot;
  final CharacterView character;
  final List<ItemDefinition> candidates;
  final ValueChanged<String?> onChange;

  @override
  Widget build(BuildContext context) {
    final scope = PlayfulScope.of(context);
    final worn = character.equipped[slot];
    final theme = Theme.of(context);
    Future<void> apply(Future<EquipOutcome> Function() f) async {
      final r = await f();
      onChange(
        r.isOk
            ? null
            : rejectionMessage(
                r.rejection!,
                character: character.definition.name,
              ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox(
            width: 64,
            child: Text(slot, style: theme.textTheme.labelLarge),
          ),
          Expanded(
            child: SizedBox(
              height: 64,
              child: candidates.isEmpty
                  ? const Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Nothing to wear yet'),
                    )
                  : ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        _Choice(
                          label: 'None',
                          selected: worn == null,
                          onTap: () => apply(
                            () => scope.kit.characters.unequip(
                              scope.profileId,
                              character.definition.id,
                              slot,
                            ),
                          ),
                          child: const Icon(Icons.block),
                        ),
                        for (final w in candidates)
                          _Choice(
                            label: w.name,
                            selected: worn?.id == w.id,
                            onTap: () => apply(
                              () => scope.kit.characters.equip(
                                scope.profileId,
                                character.definition.id,
                                w.id,
                              ),
                            ),
                            child: ItemImage(item: w, size: 44),
                          ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.child,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: label,
    child: Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: selected
            ? Theme.of(context).colorScheme.primaryContainer
            : Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: SizedBox(
            width: 64,
            height: 64,
            child: Center(child: ExcludeSemantics(child: child)),
          ),
        ),
      ),
    ),
  );
}
