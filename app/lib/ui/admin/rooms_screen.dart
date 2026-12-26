import 'package:material_ui/material_ui.dart';

import '../../core/app_info.dart';
import '../../core/models.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../rooms/room_colors.dart';
import '../scope.dart';
import '../shell.dart';
import 'meetings_part.dart';

/// The rooms the sections book, and the Google Calendar that shows their bookings.
class AdminRoomsScreen extends StatefulWidget {
  const AdminRoomsScreen({super.key});

  @override
  State<AdminRoomsScreen> createState() => _AdminRoomsScreenState();
}

class _AdminRoomsScreenState extends State<AdminRoomsScreen>
    with ReloadsWhenBack {
  List<Room>? _rooms;
  CalendarLink? _calendar;
  MeetingsLink? _meetings;

  /// The server's Google client, null where this app cannot link a calendar through it.
  String? _clientId;
  var _busy = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void reload() => _load();

  Future<void> _load() async {
    final app = context.readApp;
    try {
      final got = await app.adminRooms();
      final status = await app.authStatus();
      if (!mounted) return;
      setState(() {
        _rooms = got.rooms;
        _calendar = got.calendar;
        _meetings = got.meetings;
        _clientId = status.googleClientId;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _edit([Room? room]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _RoomDialog(room: room, rooms: _rooms!),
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

  Future<void> _withGoogle(Future<CalendarLink?> Function() ask) async {
    setState(() => _busy = true);
    try {
      final calendar = await ask();
      if (mounted && calendar != null) setState(() => _calendar = calendar);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _unlink() async {
    if (!await confirm(
      context,
      title: 'Délier l’agenda de ${_calendar!.email} ?',
      message:
          'Le calendrier des locaux y reste, mais $appName ne le tiendra plus à jour. Relier un compte ensuite y crée un nouveau calendrier.',
      action: 'Délier',
    )) {
      return;
    }
    if (!mounted) return;
    try {
      await context.readApp.unlinkCalendar();
      if (mounted) setState(() => _calendar = null);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  List<Widget> _calendarPart() {
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall;
    final app = context.readApp;
    final calendar = _calendar;
    final canLink =
        _clientId != null && (app.googleAuth?.givesServerCode ?? false);
    return [
      Text('Google Agenda', style: theme.textTheme.titleLarge),
      const SizedBox(height: 8),
      Text(
        'Les réservations confirmées s’affichent dans un nouveau calendrier, à part des autres, que $appName crée dans le compte Google relié ici, et tient à jour. Partagez-le depuis Google Agenda, dans ses paramètres. Ce qui y est ajouté à la main ne réserve pas le local.',
        style: small,
      ),
      const SizedBox(height: 16),
      if (calendar == null)
        const Text('Aucun Google Agenda n’est relié.')
      else ...[
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const DuoIcon(DuoIcons.calendarCheck),
          title: Text(calendar.calendarName),
          subtitle: Text(
            'Agenda de ${calendar.email}, relié le ${frDate(calendar.linkedAt)}',
          ),
          trailing: IconButton(
            tooltip: 'Délier',
            icon: const DuoIcon(DuoIcons.linkBreak),
            onPressed: _unlink,
          ),
        ),
        if (calendar.due > 0) ...[
          Text(
            calendar.due == 1
                ? '1 changement n’est pas encore dans l’agenda.'
                : '${calendar.due} changements ne sont pas encore dans l’agenda.',
            style: TextStyle(color: theme.colorScheme.error),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: _busy ? null : () => _withGoogle(app.sendToCalendar),
              icon: const Icon(LineIcons.arrowsClockwise),
              label: const Text('Envoyer maintenant'),
            ),
          ),
        ],
      ],
      const SizedBox(height: 16),
      if (canLink)
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: _busy
                ? null
                : () => _withGoogle(() => app.linkCalendar(_clientId!)),
            icon: const DuoIcon(DuoIcons.link),
            label: Text(
              calendar == null
                  ? 'Relier un Google Agenda'
                  : 'Relier un autre compte',
            ),
          ),
        )
      else
        Text(
          app.googleAuth?.givesServerCode ?? false
              ? 'La connexion avec Google n’est pas configurée sur ce serveur : aucun agenda ne peut y être relié.'
              : 'Un Google Agenda se relie depuis l’application web.',
          style: small,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final rooms = _rooms;
    if (rooms == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : PageBody(children: [Text(errorText(_error!))]);
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: PageBody(
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: _edit,
              icon: const Icon(LineIcons.plus),
              label: const Text('Nouveau local'),
            ),
          ),
          const SizedBox(height: 16),
          if (rooms.isEmpty) const Text('Aucun local pour l’instant.'),
          for (final r in rooms)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: RoomDot(r.color, size: 24),
              title: Text(r.name),
              subtitle: Text(
                r.needsApproval
                    ? 'À approuver par le staff d’unité'
                    : 'Réservation confirmée d’office',
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Modifier ${r.name}',
                    icon: const DuoIcon(DuoIcons.pencilSimple),
                    onPressed: () => _edit(r),
                  ),
                  IconButton(
                    tooltip: 'Supprimer ${r.name}',
                    icon: const DuoIcon(DuoIcons.trash),
                    onPressed: () => _delete(r),
                  ),
                ],
              ),
            ),
          const Divider(height: 48),
          ..._calendarPart(),
          const Divider(height: 48),
          MeetingsPart(
            link: _meetings,
            clientId: _clientId,
            onChanged: (link) => setState(() => _meetings = link),
          ),
        ],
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
  late var _color =
      widget.room?.color ??
      roomColors.keys.firstWhere(
        (c) => _roomOf(c) == null,
        orElse: () => roomColors.keys.first,
      );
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
  Room? _roomOf(int color) => widget.rooms
      .where((r) => r.color == color && r.id != widget.room?.id)
      .firstOrNull;

  Widget _swatch(int color) {
    final scheme = Theme.of(context).colorScheme;
    final other = _roomOf(color);
    final name = roomColors[color]!.name;
    return Semantics(
      button: true,
      selected: _color == color,
      child: Tooltip(
        message: other == null ? name : '$name, déjà celle de ${other.name}',
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => setState(() => _color = color),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                width: 2,
                color: _color == color ? scheme.onSurface : Colors.transparent,
              ),
            ),
            child: RoomDot(color, size: 28),
          ),
        ),
      ),
    );
  }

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
        Text(switch (_roomOf(_color)) {
          null => 'Couleur : ${roomColors[_color]!.name}',
          final other =>
            'Couleur : ${roomColors[_color]!.name}, déjà celle de ${other.name}',
        }),
        const SizedBox(height: 8),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [for (final c in roomColors.keys) _swatch(c)],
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
