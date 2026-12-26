import 'package:flutter/material.dart';

import '../icons.dart';
import '../messages.dart';

/// The [days] a task may be done on, month by month from [from] to [to]: a tap takes one off, among
/// the [skipped], or puts it back.
class TaskCalendar extends StatefulWidget {
  const TaskCalendar({
    super.key,
    required this.from,
    required this.to,
    required this.days,
    required this.skipped,
    required this.onToggle,
  });

  final DateTime from;
  final DateTime to;
  final List<DateTime> days;
  final Set<DateTime> skipped;
  final ValueChanged<DateTime> onToggle;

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
    if (!possible) {
      return Center(
        child: Text(
          '${day.day}',
          style: TextStyle(color: colors.outlineVariant),
        ),
      );
    }
    final kept = !widget.skipped.contains(day);
    return Semantics(
      label: frDayDate(day),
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
            child: Center(
              child: Text(
                '${day.day}',
                style: TextStyle(
                  color: kept ? colors.onPrimary : colors.onSurfaceVariant,
                  decoration: kept ? null : TextDecoration.lineThrough,
                ),
              ),
            ),
          ),
        ),
      ),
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
      ],
    );
  }
}
