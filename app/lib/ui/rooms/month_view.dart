import 'package:material_ui/material_ui.dart';

import '../icons.dart';
import '../messages.dart';

/// The days of [month], a week a line from its Monday, each drawn by [day]; [onPrevious] and
/// [onNext] show another month, null where there is none to show.
class MonthView extends StatelessWidget {
  const MonthView({
    super.key,
    required this.month,
    required this.rowHeight,
    required this.onPrevious,
    required this.onNext,
    required this.day,
  });

  /// Its first day.
  final DateTime month;
  final double rowHeight;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final Widget Function(DateTime day) day;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final blanks = month.weekday - 1;
    final length = DateUtils.getDaysInMonth(month.year, month.month);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Mois précédent',
              icon: const Icon(LineIcons.caretLeft),
              onPressed: onPrevious,
            ),
            Expanded(
              child: Text(
                MaterialLocalizations.of(context).formatMonthYear(month),
                textAlign: TextAlign.center,
                style: theme.textTheme.titleSmall,
              ),
            ),
            IconButton(
              tooltip: 'Mois suivant',
              icon: const Icon(LineIcons.caretRight),
              onPressed: onNext,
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
            height: rowHeight,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var d = monday; d < monday + 7; d++)
                  Expanded(
                    child: d < 1 || d > length
                        ? const SizedBox()
                        : day(DateTime(month.year, month.month, d)),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
