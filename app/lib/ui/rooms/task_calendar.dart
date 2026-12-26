import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../icons.dart';
import '../messages.dart';

/// The [days] a task may be done on, month by month from [from] to [to]: a tap takes one off, among
/// the [skipped], or puts it back. A dot marks the days of the unit's [meetings], listed under them.
/// With [notCounted], each day a meeting starts on is ticked, unless it is among them: [onCount]
/// takes it off or puts it back.
class TaskCalendar extends StatefulWidget {
  const TaskCalendar({
    super.key,
    required this.from,
    required this.to,
    required this.days,
    required this.skipped,
    required this.meetings,
    required this.onToggle,
    this.notCounted,
    required this.onCount,
  });

  final DateTime from;
  final DateTime to;
  final List<DateTime> days;
  final Set<DateTime> skipped;
  final List<Meeting> meetings;
  final ValueChanged<DateTime> onToggle;
  final Set<DateTime>? notCounted;
  final ValueChanged<DateTime> onCount;

  @override
  State<TaskCalendar> createState() => _TaskCalendarState();
}

class _TaskCalendarState extends State<TaskCalendar> {
  late DateTime _month = _first;

  DateTime get _first => DateTime(widget.from.year, widget.from.month);
  DateTime get _last => DateTime(widget.to.year, widget.to.month);

  @override
  void didUpdateWidget(TaskCalendar old) {
    super.didUpdateWidget(old);
    if (_month.isBefore(_first)) _month = _first;
    if (_month.isAfter(_last)) _month = _last;
  }

  void _turn(int months) =>
      setState(() => _month = DateTime(_month.year, _month.month + months));

  Widget _day(DateTime day, {required bool possible}) {
    final colors = Theme.of(context).colorScheme;
    final met = widget.meetings.any((m) => m.isOn(day));
    Widget number(TextStyle style, Color dot) => Stack(
      alignment: Alignment.center,
      children: [
        Text('${day.day}', style: style),
        if (met)
          Positioned(
            bottom: 3,
            child: Container(
              key: ValueKey('meeting-${isoDate(day)}'),
              width: 5,
              height: 5,
              decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
            ),
          ),
      ],
    );
    if (!possible) {
      return number(TextStyle(color: colors.outlineVariant), colors.secondary);
    }
    final kept = !widget.skipped.contains(day);
    return Semantics(
      label: '${frDayDate(day)}${met ? ', jour de réunion' : ''}',
      checked: kept,
      excludeSemantics: true,
      onTap: () => widget.onToggle(day),
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Material(
          color: kept ? colors.primary : colors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(color: kept ? colors.primary : colors.outline),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => widget.onToggle(day),
            child: number(
              TextStyle(
                color: kept ? colors.onPrimary : colors.onSurfaceVariant,
                decoration: kept ? null : TextDecoration.lineThrough,
              ),
              kept ? colors.onPrimary : colors.secondary,
            ),
          ),
        ),
      ),
    );
  }

  /// The month's meetings, a line for each day one starts on, « Dimanche 4 : Réunion, de 14:00 à
  /// 17:00 ; Conseil »; those begun before the month are on its first day, on a line of their own,
  /// which starts nothing ([starts] false).
  List<({DateTime day, bool starts, String text})> get _meetingLines {
    final last = DateTime(_month.year, _month.month + 1, 0);
    final byDay = <({DateTime day, bool starts}), List<String>>{};
    for (final m in widget.meetings) {
      if (m.fromDay.isAfter(last) || m.toDay.isBefore(_month)) continue;
      final starts = !m.fromDay.isBefore(_month);
      final title = m.title ?? 'Réunion sans titre';
      (byDay[(day: starts ? m.fromDay : _month, starts: starts)] ??= []).add(
        m.toDay.isAfter(m.fromDay)
            ? '$title, jusqu’au ${frDate(m.toDay)}'
            : m.startsAt == null
            ? title
            : '$title, de ${m.startsAt} à ${m.endsAt}',
      );
    }
    return [
      for (final MapEntry(key: (:day, :starts), value: texts) in byDay.entries)
        (
          day: day,
          starts: starts,
          text:
              '${frWeekday(day.weekday)[0].toUpperCase()}${frWeekday(day.weekday).substring(1)} ${day.day} : ${texts.join(' ; ')}',
        ),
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final days = widget.days.toSet();
    final blanks = _month.weekday - 1;
    final length = DateUtils.getDaysInMonth(_month.year, _month.month);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
          '$_count. Touchez un jour pour le retirer ou le remettre.',
          style: theme.textTheme.bodySmall,
        ),
        if (_meetingLines case final lines when lines.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Réunions du mois', style: theme.textTheme.titleSmall),
          for (final line in lines)
            if (widget.notCounted case final notCounted?
                when line.starts &&
                    !line.day.isBefore(widget.from) &&
                    !line.day.isAfter(widget.to))
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(line.text),
                value: !notCounted.contains(line.day),
                onChanged: (_) => widget.onCount(line.day),
              )
            else
              Text(line.text, style: theme.textTheme.bodySmall),
          if (widget.notCounted != null)
            Text(
              'Un tour finit à chaque réunion cochée : décochez celles qui n’en sont pas une pour cette tâche.',
              style: theme.textTheme.bodySmall,
            ),
        ],
      ],
    );
  }
}
