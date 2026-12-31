import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:playful_kit/playful_kit.dart';

import 'scope.dart';
import 'widgets.dart';

/// Child-readable explanation of a [PlaceRejection].
String placeRejectionMessage(PlaceRejection r) => switch (r) {
  PlaceRejection.unknownRoom => 'We could not find this room.',
  PlaceRejection.roomLocked => 'This room is not open yet.',
  PlaceRejection.unknownItem => 'We could not find this item.',
  PlaceRejection.itemNotOwned => 'You have not found this item yet.',
  PlaceRejection.notPlaceable => 'This item does not go in a room.',
  PlaceRejection.noCompatibleArea => 'There is no good spot for this here.',
  PlaceRejection.noneLeft => 'All of these are already in the room.',
  PlaceRejection.unknownPlacement => 'That item is not in the room any more.',
};

class _RoomData {
  _RoomData(this.rooms, this.view, this.tray);
  final List<RoomDefinition> rooms;
  final RoomView? view;
  final Map<ItemDefinition, int> tray;
}

/// Plays a short preset animation each time [nonce] changes.
class _Pulse extends StatefulWidget {
  const _Pulse({
    required this.preset,
    required this.nonce,
    required this.child,
    required this.reduce,
  });
  final String preset;
  final int nonce;
  final bool reduce;
  final Widget child;

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  );

  @override
  void didUpdateWidget(_Pulse old) {
    super.didUpdateWidget(old);
    if (old.nonce != widget.nonce &&
        !widget.reduce &&
        widget.preset != 'none') {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    child: widget.child,
    builder: (_, child) {
      final t = _c.value;
      switch (widget.preset) {
        case 'bounce':
          return Transform.translate(
            offset: Offset(0, -16 * math.sin(math.pi * t).abs()),
            child: child,
          );
        case 'wiggle':
          return Transform.rotate(
            angle: 0.12 * math.sin(2 * math.pi * 3 * t),
            child: child,
          );
        case 'spin':
          return Transform.rotate(
            angle: 2 * math.pi * Curves.easeInOut.transform(t),
            child: child,
          );
        case 'pulse':
          return Transform.scale(
            scale: 1 + 0.12 * math.sin(math.pi * t),
            child: child,
          );
        default:
          return child!;
      }
    },
  );
}

/// Decorate a room: drag items from the tray, or tap them to add. Layouts are
/// saved automatically in room coordinates, so they look the same on any screen.
class RoomPage extends StatefulWidget {
  /// Creates the page. [roomId] defaults to the first available room.
  const RoomPage({super.key, this.roomId});

  /// Room to open.
  final String? roomId;

  @override
  State<RoomPage> createState() => _RoomPageState();
}

class _RoomPageState extends State<RoomPage> {
  String? _roomId;
  String? _selected;
  String? _message;
  final _nonces = <String, int>{};
  ({String id, Offset center})? _drag;
  final _canvasKey = GlobalKey();

  Future<_RoomData> _load(PlayfulLearningKit kit, String profileId) async {
    final rooms = await kit.rooms.list(profileId);
    final id = rooms.any((r) => r.id == _roomId)
        ? _roomId
        : (widget.roomId != null && rooms.any((r) => r.id == widget.roomId))
        ? widget.roomId
        : rooms.isEmpty
        ? null
        : rooms.first.id;
    if (id == null) return _RoomData(rooms, null, const {});
    return _RoomData(
      rooms,
      await kit.rooms.view(profileId, id),
      await kit.rooms.tray(profileId, id),
    );
  }

  Future<void> _report(Future<PlaceOutcome> f) async {
    final r = await f;
    if (!mounted) return;
    setState(() {
      _message = r.isOk ? null : placeRejectionMessage(r.rejection!);
      if (r.isOk) _selected = r.placement!.id;
    });
  }

  @override
  Widget build(BuildContext context) => KitQuery<_RoomData>(
    query: _load,
    builder: (context, data) {
      final view = data.view;
      if (view == null) {
        return const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('Your room opens when you earn it. Keep learning!'),
          ),
        );
      }
      final scope = PlayfulScope.of(context);
      final kit = scope.kit;
      final room = view.definition;
      final theme = Theme.of(context);
      final selected = view.objects
          .where((o) => o.placement.id == _selected)
          .firstOrNull;

      return Column(
        children: [
          if (data.rooms.length > 1)
            Wrap(
              spacing: 8,
              children: [
                for (final r in data.rooms)
                  ChoiceChip(
                    label: Text(r.name),
                    selected: r.id == room.id,
                    onSelected: (_) => setState(() {
                      _roomId = r.id;
                      _selected = null;
                      kit.notifyChanged();
                    }),
                  ),
              ],
            ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Center(
                child: AspectRatio(
                  aspectRatio: room.aspectRatio,
                  child: LayoutBuilder(
                    builder: (context, box) =>
                        _canvas(context, scope, view, box.biggest),
                  ),
                ),
              ),
            ),
          ),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                _message!,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          if (selected != null)
            _SelectionBar(
              object: selected,
              roomId: room.id,
              tray: data.tray,
              onMessage: (m) => setState(() => _message = m),
              onDeselect: () => setState(() => _selected = null),
              onRemoved: () => setState(() => _selected = null),
            ),
          _Tray(
            tray: data.tray,
            onAdd: (item) => _report(
              kit.rooms.place(scope.profileId, room.id, item.id, 0.5, 0.5),
            ),
          ),
        ],
      );
    },
  );

  Widget _canvas(
    BuildContext context,
    PlayfulScope scope,
    RoomView view,
    Size size,
  ) {
    final kit = scope.kit;
    final room = view.definition;
    final bg = kit.catalog.asset(room.backgroundAssetId);
    final reduce = scope.motionReduced(context);
    final objects = [...view.objects]
      ..sort((a, b) {
        double bottom(PlacedObject o) =>
            o.placement.y +
            (kit.rooms.footprint(room.id, o.item.id)?.h ?? 0) / 2;
        return bottom(a).compareTo(bottom(b));
      });

    return DragTarget<String>(
      key: _canvasKey,
      onAcceptWithDetails: (d) {
        final box = _canvasKey.currentContext!.findRenderObject()! as RenderBox;
        final local = box.globalToLocal(d.offset);
        _report(
          kit.rooms.place(
            scope.profileId,
            room.id,
            d.data,
            local.dx / size.width,
            local.dy / size.height,
          ),
        );
      },
      builder: (context, _, _) => ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                onTap: () => setState(() => _selected = null),
                child: bg == null
                    ? const ColoredBox(color: Color(0xFFEEEEEE))
                    : scope.resolver.image(context, bg, fit: BoxFit.fill),
              ),
            ),
            for (final o in objects)
              _object(context, scope, room, o, size, reduce),
          ],
        ),
      ),
    );
  }

  Widget _object(
    BuildContext context,
    PlayfulScope scope,
    RoomDefinition room,
    PlacedObject o,
    Size size,
    bool reduce,
  ) {
    final kit = scope.kit;
    final fp = kit.rooms.footprint(room.id, o.item.id);
    if (fp == null) return const SizedBox.shrink();
    final id = o.placement.id;
    final dragging = _drag?.id == id;
    final cx = dragging ? _drag!.center.dx : o.placement.x * size.width;
    final cy = dragging ? _drag!.center.dy : o.placement.y * size.height;
    final w = fp.w * size.width, h = fp.h * size.height;
    final asset = kit.catalog.asset(
      o.item.assetIds.isNotEmpty
          ? o.item.assetIds.first
          : (o.item.thumbnailAssetId ?? ''),
    );
    final inter = kit.rooms.interaction(o.item.id);
    final isSel = _selected == id;
    return Positioned(
      left: cx - w / 2,
      top: cy - h / 2,
      width: w,
      height: h,
      child: Semantics(
        button: true,
        selected: isSel,
        label: o.item.name,
        child: GestureDetector(
          onTap: () => setState(() {
            _selected = id;
            _nonces[id] = (_nonces[id] ?? 0) + 1;
            _message = null;
          }),
          onPanStart: (_) => setState(() {
            _selected = id;
            _drag = (id: id, center: Offset(cx, cy));
          }),
          onPanUpdate: (d) => setState(() {
            _drag = (
              id: id,
              center: (_drag?.center ?? Offset(cx, cy)) + d.delta,
            );
          }),
          onPanEnd: (_) {
            final end = _drag;
            setState(() => _drag = null);
            if (end != null) {
              _report(
                kit.rooms.move(
                  scope.profileId,
                  room.id,
                  id,
                  end.center.dx / size.width,
                  end.center.dy / size.height,
                ),
              );
            }
          },
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: isSel
                  ? Border.all(
                      color: Theme.of(context).colorScheme.primary,
                      width: 3,
                    )
                  : null,
            ),
            child: _Pulse(
              preset: inter.preset,
              nonce: _nonces[id] ?? 0,
              reduce: reduce,
              child: asset == null
                  ? const Icon(Icons.image_not_supported_outlined)
                  : ExcludeSemantics(
                      child: scope.resolver.image(
                        context,
                        asset,
                        width: w,
                        height: h,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tray extends StatelessWidget {
  const _Tray({required this.tray, required this.onAdd});
  final Map<ItemDefinition, int> tray;
  final void Function(ItemDefinition) onAdd;

  @override
  Widget build(BuildContext context) {
    if (tray.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: Text(
          'Everything you have found is in the room. Find more by learning!',
        ),
      );
    }
    return SizedBox(
      height: 96,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        children: [
          for (final e in tray.entries)
            Padding(
              padding: const EdgeInsets.all(4),
              child: Draggable<String>(
                data: e.key.id,
                affinity: Axis.vertical,
                dragAnchorStrategy: pointerDragAnchorStrategy,
                feedback: SizedBox(
                  width: 72,
                  height: 72,
                  child: Material(
                    color: Colors.transparent,
                    child: PlayfulScope.of(context)
                        .rewrap(ItemImage(item: e.key, size: 72)),
                  ),
                ),
                childWhenDragging: Opacity(
                  opacity: .3,
                  child: _TrayTile(item: e.key, count: e.value, onTap: () {}),
                ),
                child: _TrayTile(
                  item: e.key,
                  count: e.value,
                  onTap: () => onAdd(e.key),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TrayTile extends StatelessWidget {
  const _TrayTile({
    required this.item,
    required this.count,
    required this.onTap,
  });
  final ItemDefinition item;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '${item.name}, $count left. Double tap to add to the room.',
    child: ExcludeSemantics(
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: SizedBox(
            width: 80,
            height: 80,
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: ItemImage(item: item),
                ),
                if (count > 1)
                  Positioned(
                    right: 4,
                    top: 2,
                    child: Badge(label: Text('$count')),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _SelectionBar extends StatelessWidget {
  const _SelectionBar({
    required this.object,
    required this.roomId,
    required this.tray,
    required this.onMessage,
    required this.onDeselect,
    required this.onRemoved,
  });
  final PlacedObject object;
  final String roomId;
  final Map<ItemDefinition, int> tray;
  final ValueChanged<String?> onMessage;
  final VoidCallback onDeselect;
  final VoidCallback onRemoved;

  @override
  Widget build(BuildContext context) {
    final scope = PlayfulScope.of(context);
    final kit = scope.kit;
    final p = object.placement;
    final inter = kit.rooms.interaction(object.item.id);
    final theme = Theme.of(context);

    Future<void> nudge(double dx, double dy) async {
      final r = await kit.rooms.move(
        scope.profileId,
        roomId,
        p.id,
        p.x + dx,
        p.y + dy,
      );
      onMessage(r.isOk ? null : placeRejectionMessage(r.rejection!));
    }

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          children: [
            Text(object.item.name, style: theme.textTheme.titleMedium),
            if (inter.message.isNotEmpty)
              Text(inter.message)
            else if (object.item.description.isNotEmpty)
              Text(object.item.description),
            IconButton(
              tooltip: 'Move left',
              onPressed: () => nudge(-0.03, 0),
              icon: const Icon(Icons.arrow_back),
            ),
            IconButton(
              tooltip: 'Move up',
              onPressed: () => nudge(0, -0.03),
              icon: const Icon(Icons.arrow_upward),
            ),
            IconButton(
              tooltip: 'Move down',
              onPressed: () => nudge(0, 0.03),
              icon: const Icon(Icons.arrow_downward),
            ),
            IconButton(
              tooltip: 'Move right',
              onPressed: () => nudge(0.03, 0),
              icon: const Icon(Icons.arrow_forward),
            ),
            PopupMenuButton<ItemDefinition>(
              tooltip: 'Swap for another item',
              icon: const Icon(Icons.swap_horiz),
              enabled: tray.isNotEmpty,
              onSelected: (item) async {
                final r = await kit.rooms.replace(
                  scope.profileId,
                  roomId,
                  p.id,
                  item.id,
                );
                onMessage(r.isOk ? null : placeRejectionMessage(r.rejection!));
              },
              itemBuilder: (_) => [
                for (final i in tray.keys)
                  PopupMenuItem(value: i, child: Text(i.name)),
              ],
            ),
            IconButton(
              tooltip: 'Put away',
              onPressed: () async {
                await kit.rooms.remove(scope.profileId, roomId, p.id);
                onRemoved();
              },
              icon: const Icon(Icons.delete_outline),
            ),
            IconButton(
              tooltip: 'Done',
              onPressed: onDeselect,
              icon: const Icon(Icons.check),
            ),
          ],
        ),
      ),
    );
  }
}
