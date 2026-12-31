import 'package:flutter/material.dart';
import 'package:playful_kit/playful_kit.dart';

import 'scope.dart';
import 'widgets.dart';

class _GalleryData {
  _GalleryData(this.inventory, this.collections, this.achievements);
  final List<InventoryItem> inventory;
  final List<CollectionStatus> collections;
  final List<AchievementStatus> achievements;
}

Future<_GalleryData> _load(PlayfulLearningKit kit, String profileId) async =>
    _GalleryData(
      await kit.inventory.list(profileId),
      await kit.collections.list(profileId),
      await kit.achievements.list(profileId),
    );

/// Browse stickers, collections and achievements of the active profile.
///
/// Independent of any consumer app UI: embed it as a page or tab.
///
/// [categories] limits the Stickers tab to item categories (for example
/// {'sticker', 'badge'}), so characters and wearables can live on their own
/// pages. Null shows every category.
class GalleryPage extends StatelessWidget {
  /// Creates the gallery.
  const GalleryPage({super.key, this.categories});

  /// Categories shown on the Stickers tab, or null for all.
  final Set<String>? categories;

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 3,
    child: Column(
      children: [
        const TabBar(
          tabs: [
            Tab(icon: Icon(Icons.collections_bookmark), text: 'Stickers'),
            Tab(icon: Icon(Icons.folder_special), text: 'Collections'),
            Tab(icon: Icon(Icons.emoji_events), text: 'Achievements'),
          ],
        ),
        Expanded(
          child: KitQuery<_GalleryData>(
            query: _load,
            builder: (context, data) => TabBarView(
              children: [
                _StickerGrid(data: data, categories: categories),
                _CollectionList(data: data),
                _AchievementList(data: data),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

enum _Sort { newest, name }

class _StickerGrid extends StatefulWidget {
  const _StickerGrid({required this.data, this.categories});
  final _GalleryData data;
  final Set<String>? categories;

  @override
  State<_StickerGrid> createState() => _StickerGridState();
}

class _StickerGridState extends State<_StickerGrid> {
  String? _category;
  var _sort = _Sort.newest;
  var _showLocked = true;

  @override
  Widget build(BuildContext context) {
    final catalog = PlayfulScope.of(context).kit.catalog;
    final shown = [
      for (final i in catalog.items)
        if (widget.categories?.contains(i.category) ?? true) i,
    ];
    final owned = {
      for (final i in widget.data.inventory)
        if (widget.categories?.contains(i.definition.category) ?? true)
          i.definition.id: i,
    };
    final categories = {for (final i in shown) i.category}.toList()..sort();
    var items = [
      for (final i in shown)
        if ((_category == null || i.category == _category) &&
            (_showLocked || owned.containsKey(i.id)))
          i,
    ];
    items.sort((a, b) {
      final oa = owned[a.id], ob = owned[b.id];
      if (_sort == _Sort.name) return a.name.compareTo(b.name);
      if (oa != null && ob != null) {
        return ob.entry.acquiredAt.compareTo(oa.entry.acquiredAt);
      }
      if (oa != null) return -1;
      if (ob != null) return 1;
      return a.name.compareTo(b.name);
    });
    final ownedCount = owned.length;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '$ownedCount of ${shown.length} found',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              ChoiceChip(
                label: const Text('All'),
                selected: _category == null,
                onSelected: (_) => setState(() => _category = null),
              ),
              for (final c in categories)
                ChoiceChip(
                  label: Text(c),
                  selected: _category == c,
                  onSelected: (_) => setState(() => _category = c),
                ),
              SegmentedButton<_Sort>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: _Sort.newest, label: Text('Newest')),
                  ButtonSegment(value: _Sort.name, label: Text('A to Z')),
                ],
                selected: {_sort},
                onSelectionChanged: (s) => setState(() => _sort = s.first),
              ),
              FilterChip(
                label: const Text('Show not found yet'),
                selected: _showLocked,
                onSelected: (v) => setState(() => _showLocked = v),
              ),
            ],
          ),
        ),
        Expanded(
          child: items.isEmpty
              ? const Center(child: Text('Nothing here yet. Keep learning!'))
              : GridView.builder(
                  padding: const EdgeInsets.all(12),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 150,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 0.85,
                  ),
                  itemCount: items.length,
                  itemBuilder: (_, i) =>
                      _StickerTile(item: items[i], owned: owned[items[i].id]),
                ),
        ),
      ],
    );
  }
}

class _StickerTile extends StatelessWidget {
  const _StickerTile({required this.item, required this.owned});
  final ItemDefinition item;
  final InventoryItem? owned;

  @override
  Widget build(BuildContext context) {
    final isOwned = owned != null;
    return Semantics(
      button: isOwned,
      label: isOwned ? item.name : 'Not found yet',
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: isOwned
              ? () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        PlayfulScope.of(context)
                            .rewrap(ItemDetailPage(item: owned!)),
                  ),
                )
              : null,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              children: [
                Expanded(
                  child: ItemImage(item: item, locked: !isOwned),
                ),
                const SizedBox(height: 4),
                Text(
                  isOwned ? item.name : '???',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CollectionList extends StatelessWidget {
  const _CollectionList({required this.data});
  final _GalleryData data;

  @override
  Widget build(BuildContext context) {
    final owned = {for (final i in data.inventory) i.definition.id: i};
    if (data.collections.isEmpty) {
      return const Center(child: Text('No collections yet.'));
    }
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        for (final c in data.collections)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          c.definition.name,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      if (c.isComplete)
                        const Chip(
                          avatar: Icon(Icons.check_circle, color: Colors.green),
                          label: Text('Complete'),
                        ),
                    ],
                  ),
                  if (c.definition.description.isNotEmpty)
                    Text(c.definition.description),
                  const SizedBox(height: 8),
                  Semantics(
                    label: '${c.ownedCount} of ${c.totalCount} found',
                    child: LinearProgressIndicator(
                      value: c.fraction,
                      minHeight: 10,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text('${c.ownedCount} of ${c.totalCount} found'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final i in c.items)
                        SizedBox(
                          width: 64,
                          height: 64,
                          child: InkWell(
                            onTap: owned[i.id] == null
                                ? null
                                : () => Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => PlayfulScope.of(context)
                                          .rewrap(
                                            ItemDetailPage(item: owned[i.id]!),
                                          ),
                                    ),
                                  ),
                            child: ItemImage(
                              item: i,
                              locked: owned[i.id] == null,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _AchievementList extends StatelessWidget {
  const _AchievementList({required this.data});
  final _GalleryData data;

  @override
  Widget build(BuildContext context) {
    final list = [
      for (final a in data.achievements)
        if (!a.definition.hidden || a.state == AchievementState.unlocked) a,
    ];
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        for (final a in list)
          Card(
            child: ListTile(
              minVerticalPadding: 12,
              leading: Icon(
                a.state == AchievementState.unlocked
                    ? Icons.emoji_events
                    : Icons.lock_outline,
                size: 36,
                color: a.state == AchievementState.unlocked
                    ? Colors.amber
                    : Theme.of(context).colorScheme.outline,
              ),
              title: Text(a.definition.title),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(a.definition.description),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(value: a.fraction, minHeight: 8),
                  Text(
                    a.state == AchievementState.unlocked
                        ? 'Done!'
                        : '${a.progress} of ${a.definition.threshold}',
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Large view of one owned item.
class ItemDetailPage extends StatelessWidget {
  /// Creates the detail page.
  const ItemDetailPage({super.key, required this.item});

  /// Owned item.
  final InventoryItem item;

  String _origin(PlayfulLearningKit kit) {
    final o = item.entry.origin;
    if (o.startsWith('ach:')) {
      final id = o.substring(4);
      final a = kit.configuration.gamification.achievements
          .where((x) => x.id == id)
          .firstOrNull;
      return 'Achievement: ${a?.title ?? id}';
    }
    if (o.startsWith('collection:')) {
      final id = o.substring(11);
      return 'Collection: ${kit.catalog.collection(id)?.name ?? id}';
    }
    return 'Earned by learning';
  }

  @override
  Widget build(BuildContext context) {
    final kit = PlayfulScope.of(context).kit;
    final def = item.definition;
    final theme = Theme.of(context);
    final inCollections = kit.catalog.collectionsWith(def.id).toList();
    final d = item.entry.acquiredAt.toLocal();
    return Scaffold(
      appBar: AppBar(title: Text(def.name)),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, c) {
            final wide = c.maxWidth > 640;
            final picture = Padding(
              padding: const EdgeInsets.all(24),
              child: Hero(
                tag: 'item_${def.id}',
                child: ItemImage(item: def),
              ),
            );
            final info = ListView(
              padding: const EdgeInsets.all(24),
              shrinkWrap: true,
              children: [
                Text(def.name, style: theme.textTheme.headlineMedium),
                const SizedBox(height: 8),
                if (def.description.isNotEmpty)
                  Text(def.description, style: theme.textTheme.bodyLarge),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Chip(label: Text(def.category)),
                    Chip(label: Text(def.rarity)),
                    for (final t in def.tags) Chip(label: Text(t)),
                  ],
                ),
                const SizedBox(height: 16),
                Text(_origin(kit)),
                Text(
                  'Found on ${d.year}-${d.month.toString().padLeft(2, '0')}-'
                  '${d.day.toString().padLeft(2, '0')}',
                ),
                if (item.entry.quantity > 1)
                  Text('You have ${item.entry.quantity}'),
                for (final c in inCollections) Text('Part of: ${c.name}'),
              ],
            );
            return wide
                ? Row(
                    children: [
                      Expanded(child: picture),
                      Expanded(child: info),
                    ],
                  )
                : Column(
                    children: [
                      Expanded(flex: 3, child: picture),
                      Expanded(flex: 4, child: info),
                    ],
                  );
          },
        ),
      ),
    );
  }
}
