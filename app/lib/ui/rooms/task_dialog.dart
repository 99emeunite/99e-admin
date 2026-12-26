import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../messages.dart';
import '../scope.dart';
import 'task_calendar.dart';

/// Plans a task among the sections of [page], or, for [task], changes its name and its hours: its
/// day and its turns stay as planned. Pops true once saved.
class TaskDialog extends StatefulWidget {
  const TaskDialog({super.key, required this.page, this.task});

  final TasksPage page;
  final Task? task;

  @override
  State<TaskDialog> createState() => _TaskDialogState();
}

class _TaskDialogState extends State<TaskDialog> {
  late final _name = TextEditingController(text: widget.task?.name);

  /// 0 for any day.
  var _weekday = 1;
  late var _timed = widget.task?.startsAt != null;
  late var _startsAt = _hour(widget.task?.startsAt, 18);
  late var _endsAt = _hour(widget.task?.endsAt, 20);
  late DateTime _fromDay = widget.page.today;
  late DateTime _toDay = _later(_fromDay, days: 12 * 7 - 1);

  /// Those taken off the calendar, kept while another period or weekday leaves them out.
  final _skipped = <DateTime>{};

  var _meetings = <Meeting>[];
  String? _meetingsError;
  var _meetingsAsked = false;

  /// The days of meetings that end no turn: a council, a party.
  final _notCounted = <DateTime>{};

  /// 0 for one turn over the whole period; [_untilNextMeeting] for turns that go from a meeting of
  /// the unit to the next.
  var _turnWeeks = 1;
  static const _untilNextMeeting = -1;

  /// The first day of each turn but the period's first: the days a meeting that counts starts on.
  List<DateTime> get _turnStarts => {
    for (final m in _meetings)
      if (!m.fromDay.isBefore(_fromDay) &&
          !m.fromDay.isAfter(_toDay) &&
          !_notCounted.contains(m.fromDay))
        m.fromDay,
  }.toList()..sort();

  /// In the order they take the turns.
  final _sectionIds = <int>[];
  var _busy = false;
  String? _error;

  static TimeOfDay _hour(String? hour, int otherwise) => hour == null
      ? TimeOfDay(hour: otherwise, minute: 0)
      : TimeOfDay(
          hour: int.parse(hour.substring(0, 2)),
          minute: int.parse(hour.substring(3)),
        );

  static String _text(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  static DateTime _later(DateTime day, {required int days}) =>
      DateTime(day.year, day.month, day.day + days);

  List<DateTime> get _days =>
      daysBetween(_fromDay, _toDay, _weekday == 0 ? null : _weekday);

  @override
  void initState() {
    super.initState();
    if (widget.task == null) _loadMeetings();
  }

  Future<void> _loadMeetings() async {
    final (from, to) = (_fromDay, _toDay);
    if (!widget.page.meetingsLinked || to.isBefore(from)) return;
    setState(() => _meetingsAsked = true);
    var meetings = <Meeting>[];
    String? error;
    try {
      meetings = await context.readApp.meetings(from, to);
    } catch (e) {
      error = errorText(e);
    }
    // The period may have changed meanwhile.
    if (!mounted || from != _fromDay || to != _toDay) return;
    setState(() {
      _meetings = meetings;
      _meetingsError = error;
      _meetingsAsked = false;
    });
  }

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
    final app = context.readApp;
    final name = _name.text.trim();
    final startsAt = _timed ? _text(_startsAt) : null;
    final endsAt = _timed ? _text(_endsAt) : null;
    try {
      if (widget.task case final task?) {
        await app.changeTask(
          task.id,
          name: name,
          startsAt: startsAt,
          endsAt: endsAt,
        );
      } else {
        await app.planTask(
          name: name,
          weekday: _weekday == 0 ? null : _weekday,
          startsAt: startsAt,
          endsAt: endsAt,
          fromDay: _fromDay,
          toDay: _toDay,
          skippedDays: _days.where(_skipped.contains).toList(),
          turnWeeks: _turnWeeks > 0 ? _turnWeeks : null,
          turnStarts: _turnWeeks == _untilNextMeeting ? _turnStarts : null,
          sectionIds: _sectionIds,
        );
      }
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

  Future<void> _pickDay(DateTime at, void Function(DateTime) set) async {
    final today = widget.page.today;
    final day = await showDatePicker(
      context: context,
      initialDate: at,
      // Four weeks back, the longest turn: a period may start with a turn under way.
      firstDate: _later(today, days: -28),
      lastDate: DateTime(today.year + 2, 12, 31),
    );
    if (day == null) return;
    setState(() => set(day));
    await _loadMeetings();
  }

  Future<void> _pickHour(TimeOfDay at, void Function(TimeOfDay) set) async {
    final hour = await showTimePicker(context: context, initialTime: at);
    if (hour != null) setState(() => set(hour));
  }

  /// The one section of a single turn; the next in the round otherwise.
  void _toggle(int sectionId) => setState(() {
    if (_sectionIds.remove(sectionId)) return;
    if (_turnWeeks == 0) _sectionIds.clear();
    _sectionIds.add(sectionId);
  });

  String get _rule {
    final day = _weekday == 0
        ? 'le jour qu’elle choisit'
        : 'un ${frWeekday(_weekday)}';
    if (_turnWeeks == 0) {
      return 'Un seul tour : la section fait la tâche une seule fois dans la période, $day.';
    }
    if (_turnWeeks == _untilNextMeeting) {
      return _turnStarts.isEmpty
          ? 'Aucune réunion ne coupe la période : un seul tour, pour la première section choisie.'
          : 'Les sections se relaient à chaque réunion cochée sous le calendrier, dans l’ordre où vous les choisissez : chacune fait la tâche une seule fois avant la réunion suivante, $day. Le premier tour va du début de la période à la première réunion.';
    }
    if (_turnWeeks == 1 && _weekday != 0) {
      return 'Chaque ${frWeekday(_weekday)}, une section à tour de rôle, dans l’ordre où vous les choisissez.';
    }
    return 'Les sections se relaient dans l’ordre où vous les choisissez : chacune fait la tâche une seule fois pendant son tour, $day.';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final planning = widget.task == null;
    final hoursOrdered =
        !_timed ||
        _endsAt.hour * 60 + _endsAt.minute >
            _startsAt.hour * 60 + _startsAt.minute;
    final daysOrdered = !_toDay.isBefore(_fromDay);
    // Turns cut at the meetings wait for the meetings to be read.
    final meetingsRead =
        _turnWeeks != _untilNextMeeting ||
        (!_meetingsAsked && _meetingsError == null);
    final complete =
        _name.text.trim().isNotEmpty &&
        hoursOrdered &&
        (!planning || (daysOrdered && _sectionIds.isNotEmpty && meetingsRead));
    return FormDialog(
      title: planning ? 'Planifier une tâche' : 'Modifier la tâche',
      save: !_busy && complete ? _save : null,
      children: [
        if (_error != null) ...[
          Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          const SizedBox(height: 16),
        ],
        TextField(
          controller: _name,
          maxLength: 60,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Tâche',
            hintText: 'Sortie des poubelles, nettoyage des communs…',
          ),
          onChanged: (_) => setState(() {}),
        ),
        if (planning) ...[
          const SizedBox(height: 8),
          DropdownButtonFormField<int>(
            initialValue: _weekday,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Jour'),
            items: [
              for (var d = 1; d <= 7; d++)
                DropdownMenuItem(value: d, child: Text('Le ${frWeekday(d)}')),
              const DropdownMenuItem(
                value: 0,
                child: Text('N’importe quel jour'),
              ),
            ],
            onChanged: (d) => setState(() => _weekday = d!),
          ),
        ],
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('À une heure précise'),
          subtitle: const Text(
            'Sinon, la tâche occupe toute la journée dans l’agenda.',
          ),
          value: _timed,
          onChanged: (timed) => setState(() => _timed = timed),
        ),
        if (_timed) ...[
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('De'),
              OutlinedButton(
                onPressed: () => _pickHour(_startsAt, (t) => _startsAt = t),
                child: Text(_text(_startsAt)),
              ),
              const Text('à'),
              OutlinedButton(
                onPressed: () => _pickHour(_endsAt, (t) => _endsAt = t),
                child: Text(_text(_endsAt)),
              ),
            ],
          ),
          if (!hoursOrdered)
            Text(
              'La fin doit venir après le début.',
              style: TextStyle(color: theme.colorScheme.error),
            ),
        ],
        if (planning) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('Du'),
              OutlinedButton(
                onPressed: () => _pickDay(_fromDay, (d) => _fromDay = d),
                child: Text(frDate(_fromDay)),
              ),
              const Text('au'),
              OutlinedButton(
                onPressed: () => _pickDay(_toDay, (d) => _toDay = d),
                child: Text(frDate(_toDay)),
              ),
            ],
          ),
          if (_meetingsError != null)
            Text(
              'Les réunions ne s’affichent pas. $_meetingsError',
              style: TextStyle(color: theme.colorScheme.error),
            ),
          if (daysOrdered)
            TaskCalendar(
              from: _fromDay,
              to: _toDay,
              days: _days,
              skipped: _skipped,
              meetings: _meetings,
              onToggle: (day) => setState(() {
                if (!_skipped.remove(day)) _skipped.add(day);
              }),
              notCounted: _turnWeeks == _untilNextMeeting ? _notCounted : null,
              onCount: (day) => setState(() {
                if (!_notCounted.remove(day)) _notCounted.add(day);
              }),
            )
          else
            Text(
              'La fin doit venir après le début.',
              style: TextStyle(color: theme.colorScheme.error),
            ),
          const SizedBox(height: 8),
          DropdownButtonFormField<int>(
            initialValue: _turnWeeks,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Le tour d’une section dure',
            ),
            items: [
              const DropdownMenuItem(value: 1, child: Text('1 semaine')),
              const DropdownMenuItem(value: 2, child: Text('2 semaines')),
              const DropdownMenuItem(value: 4, child: Text('4 semaines')),
              DropdownMenuItem(
                value: _untilNextMeeting,
                enabled: widget.page.meetingsLinked,
                child: Text(
                  widget.page.meetingsLinked
                      ? 'D’une réunion à la suivante'
                      : 'D’une réunion à la suivante (agenda des réunions à relier, mode admin › Locaux)',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const DropdownMenuItem(value: 0, child: Text('Toute la période')),
            ],
            onChanged: (weeks) => setState(() {
              _turnWeeks = weeks!;
              if (weeks == 0 && _sectionIds.length > 1) {
                _sectionIds.removeRange(1, _sectionIds.length);
              }
            }),
          ),
          const SizedBox(height: 16),
          Text(
            _turnWeeks == 0 ? 'Section' : 'Sections, à tour de rôle',
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final s in widget.page.everySection)
                FilterChip(
                  showCheckmark: false,
                  label: Text(switch (_sectionIds.indexOf(s.id)) {
                    -1 => s.name,
                    _ when _turnWeeks == 0 => s.name,
                    final i => '${i + 1}. ${s.name}',
                  }),
                  selected: _sectionIds.contains(s.id),
                  onSelected: (_) => _toggle(s.id),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(_rule, style: theme.textTheme.bodySmall),
        ] else ...[
          const SizedBox(height: 8),
          Text(
            'Le jour et les tours restent ceux du planning : pour les changer, planifiez une nouvelle tâche.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ],
    );
  }
}
