import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../icons.dart';
import '../planning/month_grid.dart';
import '../planning/month_loader.dart';
import '../planning/month_swipe.dart';
import '../rooms/event_colors.dart';
import '../scope.dart';
import 'task_icons.dart';
import 'turn_bar.dart';

/// The [days] a task may be done on, month by month from [from] to [to], on the grid of the
/// planning, among the unit's meetings and the turns already planned: a tap takes a day off,
/// among the [skipped], or puts it back. With [meetingDays], the days the unit meets as whoever
/// plans the task chooses them, a tap may choose one instead, or leave it out ([onMeetingDay]).
class TaskCalendar extends StatefulWidget {
  const TaskCalendar({
    super.key,
    required this.from,
    required this.to,
    required this.today,
    required this.days,
    required this.skipped,
    required this.meetingsLinked,
    required this.onToggle,
    this.meetingDays,
    this.onMeetingDay,
  });

  final DateTime from;
  final DateTime to;
  final DateTime today;
  final List<DateTime> days;
  final Set<DateTime> skipped;

  /// Whether an administrator chose the calendar of the unit's meetings.
  final bool meetingsLinked;
  final ValueChanged<DateTime> onToggle;
  final Set<DateTime>? meetingDays;
  final ValueChanged<DateTime>? onMeetingDay;

  @override
  State<TaskCalendar> createState() => _TaskCalendarState();
}

class _TaskCalendarState extends State<TaskCalendar> {
  late DateTime _month = _first;

  /// What a tap does while the meetings' days are chosen too: choose one of them, or take a day
  /// off the task.
  late var _choosingMeetings = widget.meetingDays != null;

  DateTime get _first => DateTime(widget.from.year, widget.from.month);
  DateTime get _last => DateTime(widget.to.year, widget.to.month);

  @override
  void didUpdateWidget(TaskCalendar old) {
    super.didUpdateWidget(old);
    if (_month.isBefore(_first)) _month = _first;
    if (_month.isAfter(_last)) _month = _last;
    if ((old.meetingDays == null) != (widget.meetingDays == null)) {
      _choosingMeetings = widget.meetingDays != null;
    }
  }

  void _show(DateTime month) => setState(() => _month = month);

  void _turn(int months) => _show(DateTime(_month.year, _month.month + months));

  bool _inPeriod(DateTime day) =>
      !day.isBefore(widget.from) && !day.isAfter(widget.to);

  /// What each colour of the month stands for.
  Widget _legend(MonthData<PeriodTurns> data) {
    final theme = Theme.of(context);
    final meetings = {
      for (final m in data.meetings.reversed)
        (m.souperOf != null
            ? 'Souper'
            : m.forLeaders
            ? 'Pour les animateurs'
            : 'Réunion, activité'): meetingColors(
          theme.colorScheme,
          souper: m.souperOf != null,
          forLeaders: m.forLeaders,
        ),
    };
    // A task planned twice is read once.
    final tasks = {
      for (final t in data.planned?.tasks ?? const <Task>[]) t.name: t.fixed,
    };
    Widget item(Widget mark, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        const SizedBox(width: 4),
        Flexible(child: Text(text, style: theme.textTheme.bodySmall)),
      ],
    );
    return Wrap(
      spacing: 12,
      runSpacing: 4,
      children: [
        for (final MapEntry(key: kind, value: colors) in meetings.entries)
          item(
            Container(
              width: 18,
              height: 12,
              decoration: BoxDecoration(
                color: colors.ground,
                borderRadius: BorderRadius.circular(3),
                border: switch (colors.outline) {
                  null => null,
                  final outline => Border.all(color: outline),
                },
              ),
            ),
            kind,
          ),
        for (final MapEntry(key: name, value: fixed) in tasks.entries)
          item(TaskBadge(fixed, size: 18), name),
      ],
    );
  }

  String get _count {
    final skipped = widget.days.where(widget.skipped.contains).length;
    final kept = widget.days.length - skipped;
    final days = switch (kept) {
      0 => 'Aucun jour',
      1 => '1 jour',
      _ => '$kept jours',
    };
    return skipped == 0
        ? days
        : '$days, $skipped retiré${skipped > 1 ? 's' : ''}';
  }

  String get _meetingCount {
    final chosen = widget.meetingDays!
        .where((d) => !d.isBefore(widget.from) && !d.isAfter(widget.to))
        .length;
    return switch (chosen) {
      0 => 'Aucune réunion choisie',
      1 => '1 réunion choisie',
      _ => '$chosen réunions choisies',
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final days = widget.days.toSet();
    final chosen = widget.meetingDays ?? const <DateTime>{};
    final error = TextStyle(color: theme.colorScheme.error);
    return MonthLoader(
      month: _month,
      read: context.readApp.turnsBetween,
      meetings: widget.meetingsLinked,
      builder: (context, data) {
        final tasks = {
          for (final t in data.planned?.tasks ?? const <Task>[]) t.id: t,
        };
        return MonthSwipe(
          month: _month,
          onShow: _show,
          first: _first,
          last: _last,
          builder: (_, slide) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.meetingDays != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: true, label: Text('Réunions')),
                      ButtonSegment(
                        value: false,
                        label: Text('Jours de la tâche'),
                      ),
                    ],
                    selected: {_choosingMeetings},
                    onSelectionChanged: (to) =>
                        setState(() => _choosingMeetings = to.single),
                  ),
                ),
              Row(
                children: [
                  IconButton(
                    tooltip: 'Mois précédent',
                    icon: const Icon(LineIcons.caretLeft),
                    onPressed: _month.isAfter(_first) ? () => _turn(-1) : null,
                  ),
                  Expanded(
                    child: Text(
                      MaterialLocalizations.of(context).formatMonthYear(_month),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Mois suivant',
                    icon: const Icon(LineIcons.caretRight),
                    onPressed: _month.isBefore(_last) ? () => _turn(1) : null,
                  ),
                ],
              ),
              if (data.error case final message?) Text(message, style: error),
              if (data.meetingsError case final message?)
                Text('Les réunions ne s’affichent pas. $message', style: error),
              slide(
                MonthGrid(
                  month: _month,
                  today: widget.today,
                  marks: [
                    for (final turn
                        in data.planned?.turns ?? const <TaskTurn>[])
                      turnMark(turn, tasks[turn.taskId]!, theme.colorScheme),
                  ],
                  meetings: data.meetings,
                  onDay: (day) => _choosingMeetings
                      ? (_inPeriod(day)
                            ? () => widget.onMeetingDay!(day)
                            : null)
                      : (days.contains(day)
                            ? () => widget.onToggle(day)
                            : null),
                  look: (day) {
                    final possible = days.contains(day);
                    final kept = possible && !widget.skipped.contains(day);
                    return DayLook(
                      kept: kept,
                      removed: possible && !kept,
                      ringed: chosen.contains(day),
                      faint:
                          !possible && !(_choosingMeetings && _inPeriod(day)),
                      checked: _choosingMeetings ? chosen.contains(day) : kept,
                    );
                  },
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _choosingMeetings
                    ? '$_meetingCount. Touche les jours où l’unité se réunit : un tour finit à chacun.'
                    : '$_count. Touche un jour pour le retirer ou le remettre.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              _legend(data),
            ],
          ),
        );
      },
    );
  }
}
