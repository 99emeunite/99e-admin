import 'dart:ui';

import 'package:material_ui/material_ui.dart';

/// Turns to the month before or after [month] when a finger slides across what [builder] builds.
/// The part given to its `slide` follows the finger.
class MonthSwipe extends StatefulWidget {
  const MonthSwipe({
    super.key,
    required this.month,
    required this.onShow,
    this.first,
    this.last,
    required this.builder,
  });

  /// Its first day.
  final DateTime month;

  /// Given the first day of the month to show.
  final ValueChanged<DateTime> onShow;

  /// The first day of the earliest and of the latest month to turn to; any when null.
  final DateTime? first;
  final DateTime? last;
  final Widget Function(BuildContext context, Widget Function(Widget) slide)
  builder;

  @override
  State<MonthSwipe> createState() => _MonthSwipeState();
}

class _MonthSwipeState extends State<MonthSwipe>
    with SingleTickerProviderStateMixin {
  /// In logical pixels a second: a slower finger turns the month only once far enough.
  static const _flick = 300;
  static const _farEnough = 0.3;

  /// Where the month is, in widths of it: at 1 it has left by the right, at -1 by the left.
  late final _side = AnimationController(
    vsync: this,
    value: 0,
    lowerBound: -1,
    upperBound: 1,
  );
  late final _position = _side.drive(
    Tween(begin: Offset.zero, end: const Offset(1, 0)),
  );

  @override
  void dispose() {
    _side.dispose();
    super.dispose();
  }

  void _drag(DragUpdateDetails details) {
    final DateTime? first = widget.first, last = widget.last;
    _side.value = clampDouble(
      _side.value + details.primaryDelta! / context.size!.width,
      last == null || widget.month.isBefore(last) ? -1 : 0,
      first == null || widget.month.isAfter(first) ? 1 : 0,
    );
  }

  void _release(DragEndDetails details) {
    final speed = details.primaryVelocity!;
    final side = _side.value.sign;
    final turns = speed.abs() >= _flick
        ? speed.sign == side
        : _side.value.abs() >= _farEnough;
    if (turns) {
      _turn(side);
    } else {
      _settle();
    }
  }

  Future<void> _turn(double side) async {
    // Never ends if a finger takes the month back meanwhile.
    await _side.animateTo(
      side,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeIn,
    );
    final month = widget.month;
    widget.onShow(DateTime(month.year, month.month - side.toInt()));
    _side.value = -side;
    _settle();
  }

  void _settle() => _side.animateTo(
    0,
    duration: const Duration(milliseconds: 200),
    curve: Curves.easeOut,
  );

  @override
  Widget build(BuildContext context) => GestureDetector(
    // A mouse has the buttons.
    supportedDevices: const {PointerDeviceKind.touch, PointerDeviceKind.stylus},
    // So has a screen reader.
    excludeFromSemantics: true,
    onHorizontalDragUpdate: _drag,
    onHorizontalDragEnd: _release,
    child: widget.builder(
      context,
      (child) => ClipRect(
        child: SlideTransition(position: _position, child: child),
      ),
    ),
  );
}
