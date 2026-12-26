import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../icons.dart';
import '../messages.dart';

/// The [days] a task may be done on, month by month from [from] to [to]: a tap takes one off, among
/// the [skipped], or puts it back. A dot marks the days the unit's calendar has [meetings] on, listed
/// under them. With [meetingDays], the days the unit meets as whoever plans the task chooses them,
/// a tap may choose one instead, or leave it out ([onMeetingDay]): a ring marks them.
class TaskCalendar extends StatefulWidget {
  const TaskCalendar({
    super.key,
    required this.from,
    required this.to,
    required this.days,
    required this.skipped,
    required this.meetings,
    required this.onToggle,
    this.meetingDays,
    required this.onMeetingDay,
  });

  final DateTime from;
  final DateTime to;
  final List<DateTime> days;
  final Set<DateTime> skipped;
  final List<Meeting> meetings;
  final ValueChanged<DateTime> onToggle;
  final Set<DateTime>? meetingDays;
  final ValueChanged<DateTime> onMeetingDay;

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

  void _turn(int months) =>
      setState(() => _month = DateTime(_month.year, _month.month + months));

  Widget _day(DateTime day, {required bool possible}) {
    final colors = Theme.of(context).colorScheme;
    final met = widget.meetings.any((m) => m.isOn(day));
    final chosen = widget.meetingDays?.contains(day) ?? false;
    final kept = possible && !widget.skipped.contains(day);
    final inPeriod = !day.isBefore(widget.from) && !day.isAfter(widget.to);
    final onTap = _choosingMeetings
        ? (inPeriod ? () => widget.onMeetingDay(day) : null)
        : (possible ? () => widget.onToggle(day) : null);
    final number = Stack(
      alignment: Alignment.center,
      children: [
        Text(
          '${day.day}',
          style: TextStyle(
            color: kept
                ? colors.onPrimary
                : possible || (_choosingMeetings && inPeriod)
                ? colors.onSurfaceVariant
                : colors.outlineVariant,
            decoration: possible && !kept ? TextDecoration.lineThrough : null,
          ),
        ),
        if (met)
          Positioned(
            bottom: 3,
            child: Container(
              key: ValueKey('meeting-${isoDate(day)}'),
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                color: kept ? colors.onPrimary : colors.secondary,
                shape: BoxShape.circle,
              ),
            ),
          ),
      ],
    );
    return Semantics(
      label:
          '${frDayDate(day)}${chosen ? ', réunion choisie' : ''}${met ? ', événement à l’agenda' : ''}',
      checked: onTap == null ? null : (_choosingMeetings ? chosen : kept),
      excludeSemantics: true,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Material(
          color: kept ? colors.primary : colors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: chosen
                ? BorderSide(color: colors.secondary, width: 3)
                : possible
                ? BorderSide(color: kept ? colors.primary : colors.outline)
                : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(onTap: onTap, child: number),
        ),
      ),
    );
  }

  /// The month's meetings, a line for each day one starts on, « Dimanche 4 : Réunion, de 14:00 à
  /// 17:00 ; Conseil »; one begun before is on the first of the month.
  List<String> get _meetingLines {
    final last = DateTime(_month.year, _month.month + 1, 0);
    final byDay = <DateTime, List<String>>{};
    for (final m in widget.meetings) {
      if (m.fromDay.isAfter(last) || m.toDay.isBefore(_month)) continue;
      final day = m.fromDay.isBefore(_month) ? _month : m.fromDay;
      final title = m.title ?? 'Réunion sans titre';
      (byDay[day] ??= []).add(
        m.toDay.isAfter(m.fromDay)
            ? '$title, jusqu’au ${frDate(m.toDay)}'
            : m.startsAt == null
            ? title
            : '$title, de ${m.startsAt} à ${m.endsAt}',
      );
    }
    return [
      for (final MapEntry(key: day, value: texts) in byDay.entries)
        '${frWeekday(day.weekday)[0].toUpperCase()}${frWeekday(day.weekday).substring(1)} ${day.day} : ${texts.join(' ; ')}',
    ];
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
    final blanks = _month.weekday - 1;
    final length = DateUtils.getDaysInMonth(_month.year, _month.month);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.meetingDays != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: true, label: Text('Réunions')),
                ButtonSegment(value: false, label: Text('Jours de la tâche')),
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
        Row(
          children: [
            for (var d = 1; d <= 7; d++)
              Expanded(
                child: Text(
                  frWeekday(d)[0].toUpperCase(),
                  textAlign: TextAlign.center,
                  semanticsLabel: frWeekday(d),
                  style: theme.textTheme.bodySmall,
                ),
              ),
          ],
        ),
        for (var monday = 1 - blanks; monday <= length; monday += 7)
          SizedBox(
            height: 40,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var d = monday; d < monday + 7; d++)
                  Expanded(
                    child: d < 1 || d > length
                        ? const SizedBox()
                        : _day(
                            DateTime(_month.year, _month.month, d),
                            possible: days.contains(
                              DateTime(_month.year, _month.month, d),
                            ),
                          ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 4),
        Text(
          _choosingMeetings
              ? '$_meetingCount. Touchez les jours où l’unité se réunit : un tour finit à chacun.${widget.meetings.isEmpty ? '' : ' Un point marque un événement de l’agenda.'}'
              : '$_count. Touchez un jour pour le retirer ou le remettre.',
          style: theme.textTheme.bodySmall,
        ),
        if (_meetingLines case final lines when lines.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Réunions du mois', style: theme.textTheme.titleSmall),
          for (final line in lines)
            Text(line, style: theme.textTheme.bodySmall),
        ],
      ],
    );
  }
}
