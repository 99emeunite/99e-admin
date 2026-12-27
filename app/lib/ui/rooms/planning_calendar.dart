import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../icons.dart';
import '../messages.dart';
import '../scope.dart';
import 'event_colors.dart';
import 'month_view.dart';
import 'task_icons.dart';
import 'task_texts.dart';

/// The planning month by month: on each day, the unit's meetings, for whoever may read them, and the
/// turns that [shows] keeps, in the colour of their task; under the month, those of the day touched,
/// each turn drawn by [card]. It reads the turns again with each new [page].
class PlanningCalendar extends StatefulWidget {
  const PlanningCalendar({
    super.key,
    required this.page,
    required this.shows,
    required this.card,
  });

  final TasksPage page;
  final bool Function(TaskTurn turn) shows;
  final Widget Function(TaskTurn turn, Task task) card;

  @override
  State<PlanningCalendar> createState() => _PlanningCalendarState();
}

class _PlanningCalendarState extends State<PlanningCalendar> {
  late var _month = DateTime(widget.page.today.year, widget.page.today.month);
  late DateTime? _day = widget.page.today;

  /// Null until the month's are read.
  PeriodTurns? _turns;
  String? _error;
  var _meetings = <Meeting>[];
  String? _meetingsError;

  bool get _readsMeetings => widget.page.plans && widget.page.meetingsLinked;

  @override
  void initState() {
    super.initState();
    _loadTurns();
    _loadMeetings();
  }

  @override
  void didUpdateWidget(PlanningCalendar old) {
    super.didUpdateWidget(old);
    if (old.page != widget.page) _loadTurns();
  }

  DateTime get _lastDay => DateTime(_month.year, _month.month + 1, 0);

  Future<void> _loadTurns() async {
    final month = _month;
    PeriodTurns? turns;
    String? error;
    try {
      turns = await context.readApp.turnsBetween(month, _lastDay);
    } catch (e) {
      error = errorText(e);
    }
    // Another month may be shown meanwhile.
    if (!mounted || month != _month) return;
    setState(() {
      _turns = turns ?? _turns;
      _error = error;
    });
  }

  Future<void> _loadMeetings() async {
    if (!_readsMeetings) return;
    final month = _month;
    var meetings = <Meeting>[];
    String? error;
    try {
      meetings = await context.readApp.meetings(month, _lastDay);
    } catch (e) {
      error = errorText(e);
    }
    if (!mounted || month != _month) return;
    setState(() {
      _meetings = meetings;
      _meetingsError = error;
    });
  }

  void _turn(int months) {
    final today = widget.page.today;
    setState(() {
      _month = DateTime(_month.year, _month.month + months);
      _day = DateUtils.isSameMonth(_month, today) ? today : null;
      _turns = null;
      _error = null;
      _meetings = [];
      _meetingsError = null;
    });
    _loadTurns();
    _loadMeetings();
  }

  /// The turns of each day of the month, with their task.
  Map<DateTime, List<(TaskTurn, Task)>> get _byDay {
    final byDay = <DateTime, List<(TaskTurn, Task)>>{};
    if (_turns case final read?) {
      final tasks = {for (final t in read.tasks) t.id: t};
      for (final turn in read.turns.where(widget.shows)) {
        final task = tasks[turn.taskId]!;
        for (final day in turn.shownOn(task)) {
          if (DateUtils.isSameMonth(day, _month)) {
            (byDay[day] ??= []).add((turn, task));
          }
        }
      }
    }
    return byDay;
  }

  static const _entryHeight = 18.0;

  /// How many a day has room for: a Sunday often holds a meeting and several tasks.
  static const _dayEntries = 4;

  /// A line of a day: its icon, then, where the day is wide enough to read some of it, its text.
  Widget _entry(IconData icon, String text, Color ground) {
    final ink = inkOn(ground);
    return Container(
      height: _entryHeight - 2,
      margin: const EdgeInsets.only(bottom: 2),
      padding: const EdgeInsets.symmetric(horizontal: 2),
      decoration: BoxDecoration(
        color: ground,
        borderRadius: BorderRadius.circular(3),
      ),
      child: LayoutBuilder(
        builder: (_, box) => box.maxWidth < 56
            ? Center(child: Icon(icon, size: 14, color: ink))
            : Row(
                children: [
                  Icon(icon, size: 14, color: ink),
                  const SizedBox(width: 3),
                  Expanded(
                    child: Text(
                      text,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.fade,
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(fontSize: 12, height: 1.1, color: ink),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _cell(DateTime day, List<(TaskTurn, Task)> turns) {
    final scheme = Theme.of(context).colorScheme;
    final meetings = _meetings.where((m) => m.isOn(day)).toList();
    final entries = [
      for (final m in meetings)
        _entry(DuoIcons.usersThree.line, meetingTitle(m), scheme.primary),
      for (final (turn, task) in turns)
        _entry(
          turn.doneOn == null ? taskIcon(task.fixed).line : LineIcons.check,
          turn.section,
          taskColor(task.fixed, scheme),
        ),
    ];
    final shown = entries.length > _dayEntries
        ? _dayEntries - 1
        : entries.length;
    final today = DateUtils.isSameDay(day, widget.page.today);
    final chosen = day == _day;
    return Semantics(
      button: true,
      selected: chosen,
      excludeSemantics: true,
      label: [
        frDayDate(day),
        for (final m in meetings) meetingText(m),
        for (final (turn, task) in turns)
          '${task.name}, ${turn.section}${turn.doneOn == null ? '' : ', faite'}',
      ].join(' ; '),
      onTap: () => setState(() => _day = day),
      child: Padding(
        padding: const EdgeInsets.all(1),
        child: Material(
          color: scheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(6),
            side: chosen
                ? BorderSide(color: scheme.secondary, width: 2)
                : BorderSide(color: scheme.surfaceContainerHighest),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => setState(() => _day = day),
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${day.day}',
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.3,
                      fontWeight: today ? FontWeight.w600 : null,
                      color: today ? scheme.secondary : scheme.onSurface,
                    ),
                  ),
                  ...entries.take(shown),
                  if (shown < entries.length)
                    Text(
                      '+${entries.length - shown}',
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.2,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// What each colour of the month stands for.
  Widget _legend(Iterable<Task> tasks) {
    final style = Theme.of(context).textTheme.bodySmall;
    // A task planned twice is read once.
    final byName = {for (final t in tasks) t.name: t.fixed};
    return Wrap(
      spacing: 12,
      runSpacing: 4,
      children: [
        for (final MapEntry(key: name, value: fixed) in byName.entries)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TaskBadge(fixed, size: 18),
              const SizedBox(width: 4),
              Flexible(child: Text(name, style: style)),
            ],
          ),
      ],
    );
  }

  List<Widget> _details(DateTime day, List<(TaskTurn, Task)> turns) {
    final meetings = _meetings.where((m) => m.isOn(day)).toList();
    return [
      const SizedBox(height: 16),
      Text(frDayDate(day), style: Theme.of(context).textTheme.titleLarge),
      if (meetings.isEmpty && turns.isEmpty)
        Text(
          _readsMeetings
              ? 'Ni réunion ni tâche ce jour-là.'
              : 'Aucune tâche ce jour-là.',
        ),
      for (final m in meetings)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            children: [
              const DuoIcon(DuoIcons.usersThree),
              const SizedBox(width: 8),
              Expanded(child: Text(meetingText(m))),
            ],
          ),
        ),
      for (final (turn, task) in turns) widget.card(turn, task),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final byDay = _byDay;
    final error = TextStyle(color: theme.colorScheme.error);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MonthView(
          month: _month,
          rowHeight: 26 + _dayEntries * _entryHeight,
          onPrevious: () => _turn(-1),
          onNext: () => _turn(1),
          day: (day) => _cell(day, byDay[day] ?? const []),
        ),
        const SizedBox(height: 8),
        if (_error != null) Text(_error!, style: error),
        if (_meetingsError != null)
          Text(
            'Les réunions ne s’affichent pas. $_meetingsError',
            style: error,
          ),
        _legend(byDay.values.expand((turns) => turns).map((t) => t.$2)),
        if (_day case final day?)
          ..._details(day, byDay[day] ?? const [])
        else ...[
          const SizedBox(height: 8),
          Text(
            'Touchez un jour pour en lire le détail.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ],
    );
  }
}
