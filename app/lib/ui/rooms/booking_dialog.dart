import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../scope.dart';
import 'event_colors.dart';

/// Books a room of [page], [roomId] first, for a section the member leads; pops when it starts
/// once booked.
class BookingDialog extends StatefulWidget {
  const BookingDialog({super.key, required this.page, this.roomId});

  final RoomsPage page;
  final int? roomId;

  @override
  State<BookingDialog> createState() => _BookingDialogState();
}

class _BookingDialogState extends State<BookingDialog> {
  late var _room = widget.page.rooms.firstWhere(
    (r) => r.id == widget.roomId,
    orElse: () => widget.page.rooms.first,
  );
  late var _sectionId = widget.page.sections.first.id;
  final _title = TextEditingController();
  late DateTime _startsAt;
  late DateTime _endsAt;
  var _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _startsAt = DateTime(now.year, now.month, now.day + 1, 14);
    _endsAt = DateTime(now.year, now.month, now.day + 1, 17);
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.readApp.bookRoom(
        _room.id,
        sectionId: _sectionId,
        title: _title.text.trim(),
        startsAt: _startsAt,
        endsAt: _endsAt,
      );
      if (mounted) Navigator.pop(context, _startsAt);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = errorText(e);
        });
      }
    }
  }

  Future<DateTime?> _pickDay(DateTime at) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final day = await showDatePicker(
      context: context,
      initialDate: at,
      firstDate: today,
      lastDate: DateTime(today.year + 2, 12, 31),
    );
    return day?.copyWith(hour: at.hour, minute: at.minute);
  }

  Future<DateTime?> _pickTime(DateTime at) async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(at),
    );
    return time == null
        ? null
        : at.copyWith(hour: time.hour, minute: time.minute);
  }

  /// The end moves with the start: a meeting put off a week lasts as long.
  void _setStart(DateTime? at) {
    if (at == null) return;
    setState(() {
      // Between the clocks' hours, not the time elapsed, which a change to summer time shortens.
      final lasts = _clock(_endsAt).difference(_clock(_startsAt));
      final end = _clock(at).add(lasts);
      _startsAt = at;
      _endsAt = DateTime(end.year, end.month, end.day, end.hour, end.minute);
    });
  }

  static DateTime _clock(DateTime d) =>
      DateTime.utc(d.year, d.month, d.day, d.hour, d.minute);

  void _setEnd(DateTime? at) {
    if (at != null) setState(() => _endsAt = at);
  }

  Widget _when(String label, DateTime at, void Function(DateTime?) set) => Row(
    children: [
      Expanded(
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const AppIcon(AppIcons.calendarBlank),
          title: Text(frDate(at)),
          subtitle: Text(label),
          onTap: () async => set(await _pickDay(at)),
        ),
      ),
      OutlinedButton(
        onPressed: () async => set(await _pickTime(at)),
        child: Text(frTime(at)),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final page = widget.page;
    final ordered = _endsAt.isAfter(_startsAt);
    return FormDialog(
      title: 'Réserver un local',
      save: !_busy && ordered && _title.text.trim().isNotEmpty ? _save : null,
      children: [
        if (_error != null) ...[
          Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          const SizedBox(height: 16),
        ],
        DropdownButtonFormField<Room>(
          initialValue: _room,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Local'),
          items: [
            for (final r in page.rooms)
              DropdownMenuItem(
                value: r,
                child: Row(
                  children: [
                    ColorDot(r.color),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(r.name, overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
              ),
          ],
          onChanged: (r) => setState(() => _room = r!),
        ),
        if (_room.needsApproval && !page.decides) ...[
          const SizedBox(height: 8),
          Text(
            'Le staff d’unité doit approuver la réservation de ce local. En attendant sa réponse, la plage est retenue.',
            style: theme.textTheme.bodySmall,
          ),
        ],
        if (page.sections.length > 1) ...[
          const SizedBox(height: 16),
          DropdownButtonFormField<int>(
            initialValue: _sectionId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Section'),
            items: [
              for (final s in page.sections)
                DropdownMenuItem(value: s.id, child: Text(s.name)),
            ],
            onChanged: (id) => setState(() => _sectionId = id!),
          ),
        ],
        const SizedBox(height: 16),
        TextField(
          controller: _title,
          maxLength: 80,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Pour quoi ?',
            hintText: 'Réunion, hike, conseil…',
          ),
          onChanged: (_) => setState(() {}),
        ),
        _when('Début', _startsAt, _setStart),
        _when('Fin', _endsAt, _setEnd),
        if (!ordered)
          Text(
            'La fin doit venir après le début.',
            style: TextStyle(color: theme.colorScheme.error),
          ),
      ],
    );
  }
}
