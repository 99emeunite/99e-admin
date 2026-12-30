import 'package:material_ui/material_ui.dart';

import '../icons.dart';

/// The [name] of what is shown, between the buttons that turn to what comes before and after, each
/// off when null; then [back].
class TurnBar extends StatelessWidget {
  const TurnBar({
    super.key,
    required this.name,
    required this.previous,
    required this.onPrevious,
    required this.next,
    required this.onNext,
    this.back,
  });

  final Widget name;

  /// What the buttons say.
  final String previous;
  final String next;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final Widget? back;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      IconButton(
        tooltip: previous,
        visualDensity: VisualDensity.compact,
        icon: const Icon(LineIcons.caretLeft),
        onPressed: onPrevious,
      ),
      DefaultTextStyle(
        style: Theme.of(context).textTheme.titleMedium!,
        softWrap: false,
        overflow: TextOverflow.fade,
        child: name,
      ),
      IconButton(
        tooltip: next,
        visualDensity: VisualDensity.compact,
        icon: const Icon(LineIcons.caretRight),
        onPressed: onNext,
      ),
      ?back,
    ],
  );
}
