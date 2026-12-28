import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';
import 'event_colors.dart';

/// The rooms the sections book, which the unit staff and the administrators define.
class RoomListScreen extends StatefulWidget {
  const RoomListScreen({super.key});

  @override
  State<RoomListScreen> createState() => _RoomListScreenState();
}

class _RoomListScreenState extends State<RoomListScreen> with ReloadsWhenBack {
  RoomsPage? _page;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void reload() => _load();

  Future<void> _load() async {
    try {
      final page = await context.readApp.rooms();
      if (!mounted) return;
      setState(() {
        _page = page;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _edit([Room? room]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _RoomDialog(room: room, rooms: _page!.rooms),
    );
    if (saved == true) await _load();
  }

  Future<void> _delete(Room room) async {
    if (!await confirm(
      context,
      title: 'Supprimer « ${room.name} » ?',
      message: 'Les sections ne pourront plus réserver ce local.',
      action: 'Supprimer',
    )) {
      return;
    }
    if (!mounted) return;
    try {
      await context.readApp.deleteRoom(room.id);
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  List<Widget> _body(RoomsPage page) => [
    if (page.decides) ...[
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.icon(
          onPressed: _edit,
          icon: const Icon(LineIcons.plus),
          label: const Text('Nouveau local'),
        ),
      ),
      const SizedBox(height: 16),
    ] else ...[
      Text(
        'Le staff d’unité et les administrateurs définissent les locaux.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
      const SizedBox(height: 8),
    ],
    if (page.rooms.isEmpty) const Text('Aucun local pour l’instant.'),
    for (final r in page.rooms)
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: ColorDot(r.color, size: 24),
        title: Text(r.name),
        subtitle: Text(
          r.needsApproval
              ? 'À approuver par le staff d’unité'
              : 'Réservation confirmée d’office',
        ),
        trailing: page.decides
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Modifier ${r.name}',
                    icon: const AppIcon(AppIcons.pencilSimple),
                    onPressed: () => _edit(r),
                  ),
                  IconButton(
                    tooltip: 'Supprimer ${r.name}',
                    icon: const AppIcon(AppIcons.trash),
                    onPressed: () => _delete(r),
                  ),
                ],
              )
            : null,
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final page = _page;
    return Scaffold(
      appBar: PageBar(title: const Text('Liste des locaux')),
      body: page == null
          ? _error == null
                ? const Center(child: CircularProgressIndicator())
                : PageBody(children: [Text(errorText(_error!))])
          : RefreshIndicator(
              onRefresh: _load,
              child: PageBody(children: _body(page)),
            ),
    );
  }
}

class _RoomDialog extends StatefulWidget {
  const _RoomDialog({this.room, required this.rooms});

  final Room? room;

  /// Every room, for a new one to take a colour none has.
  final List<Room> rooms;

  @override
  State<_RoomDialog> createState() => _RoomDialogState();
}

class _RoomDialogState extends State<_RoomDialog> {
  late final _name = TextEditingController(text: widget.room?.name);
  late var _color = widget.room?.color ?? ColorPicker.free(_roomOf);
  late var _needsApproval = widget.room?.needsApproval ?? false;
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.readApp.saveRoom(
        widget.room?.id,
        name: _name.text.trim(),
        needsApproval: _needsApproval,
        color: _color,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = errorText(e);
        });
      }
    }
  }

  /// The other room of this colour.
  String? _roomOf(int color) => widget.rooms
      .where((r) => r.color == color && r.id != widget.room?.id)
      .firstOrNull
      ?.name;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.room == null ? 'Nouveau local' : 'Modifier le local'),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _name,
          autofocus: widget.room == null,
          maxLength: 60,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Nom'),
          onChanged: (_) => setState(() {}),
        ),
        ColorPicker(
          color: _color,
          takenBy: _roomOf,
          onPicked: (color) => setState(() => _color = color),
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Réservations à approuver'),
          subtitle: const Text('Par le staff d’unité ou un administrateur'),
          value: _needsApproval,
          onChanged: (on) => setState(() => _needsApproval = on),
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('Annuler'),
      ),
      FilledButton(
        onPressed: _busy || _name.text.trim().isEmpty ? null : _save,
        child: const Text('Enregistrer'),
      ),
    ],
  );
}
