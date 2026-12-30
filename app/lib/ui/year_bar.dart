import 'package:material_ui/material_ui.dart';

import 'planning/turn_bar.dart';

/// The [year] shown, on one line however many [years] there are, between the buttons that turn to
/// those beside it ([onShow]), and the one back to the [current].
class YearBar<T> extends StatelessWidget {
  const YearBar({
    super.key,
    required this.years,
    required this.year,
    this.current,
    required this.label,
    required this.onShow,
  });

  /// The latest first.
  final List<T> years;
  final T year;

  /// Null where no year is under way.
  final T? current;
  final String Function(T year) label;
  final ValueChanged<T> onShow;

  @override
  Widget build(BuildContext context) {
    final at = years.indexOf(year);
    return TurnBar(
      name: Text(label(year)),
      previous: 'Année précédente',
      onPrevious: at + 1 < years.length ? () => onShow(years[at + 1]) : null,
      next: 'Année suivante',
      onNext: at > 0 ? () => onShow(years[at - 1]) : null,
      back: switch (current) {
        final current? when current != year => Flexible(
          child: TextButton(
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              // Whole on a phone of 360 px, a button of the page's own beside it.
              padding: const EdgeInsets.symmetric(horizontal: 4),
            ),
            onPressed: () => onShow(current),
            child: const Text(
              'Année en cours',
              softWrap: false,
              overflow: TextOverflow.fade,
            ),
          ),
        ),
        _ => null,
      },
    );
  }
}
