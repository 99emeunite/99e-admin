import 'package:material_ui/material_ui.dart';

import '../icons.dart';

/// The name of the [month] shown, between the buttons that turn to another ([onShow]), and the one
/// back to that of [today]; then [trailing].
class MonthBar extends StatelessWidget {
  const MonthBar({
    super.key,
    required this.month,
    required this.today,
    required this.onShow,
    this.trailing,
  });

  /// Its first day.
  final DateTime month;
  final DateTime today;

  /// Given the first day of the month to show.
  final ValueChanged<DateTime> onShow;
  final Widget? trailing;

  /// A phone's line has no room for the [words]: the day's number on a calendar stands for them.
  Widget _todayButton({required bool words}) {
    void show() => onShow(DateTime(today.year, today.month));
    return words
        ? TextButton(onPressed: show, child: const Text('Aujourd’hui'))
        : IconButton(
            tooltip: 'Aujourd’hui',
            visualDensity: VisualDensity.compact,
            onPressed: show,
            icon: Stack(
              alignment: Alignment.center,
              children: [
                const Icon(LineIcons.calendarBlank),
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(
                    '${today.day}',
                    textScaler: TextScaler.noScaling,
                    style: const TextStyle(
                      fontSize: 10,
                      height: 1,
                      letterSpacing: 0,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Row(
      children: [
        Expanded(
          child: Row(
            children: [
              IconButton(
                tooltip: 'Mois précédent',
                visualDensity: VisualDensity.compact,
                icon: const Icon(LineIcons.caretLeft),
                onPressed: () => onShow(DateTime(month.year, month.month - 1)),
              ),
              Flexible(
                child: Text(
                  MaterialLocalizations.of(context).formatMonthYear(month),
                  softWrap: false,
                  overflow: TextOverflow.fade,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                tooltip: 'Mois suivant',
                visualDensity: VisualDensity.compact,
                icon: const Icon(LineIcons.caretRight),
                onPressed: () => onShow(DateTime(month.year, month.month + 1)),
              ),
              if (!DateUtils.isSameMonth(month, today))
                _todayButton(words: box.maxWidth >= 500),
            ],
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

/// Whether the month is a [grid] above its list, or its list alone.
class MonthViewButtons extends StatelessWidget {
  const MonthViewButtons({
    super.key,
    required this.grid,
    required this.onChanged,
  });

  final bool grid;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ToggleButtons(
      isSelected: [grid, !grid],
      onPressed: (i) => onChanged(i == 0),
      constraints: const BoxConstraints(minWidth: 40, minHeight: 36),
      borderRadius: BorderRadius.circular(18),
      borderWidth: 1.5,
      borderColor: scheme.outline,
      selectedBorderColor: scheme.outline,
      fillColor: scheme.primaryContainer,
      children: const [
        Tooltip(
          message: 'Grille du mois',
          child: AppIcon(AppIcons.calendarDots),
        ),
        Tooltip(message: 'Liste du mois', child: AppIcon(AppIcons.listBullets)),
      ],
    );
  }
}
