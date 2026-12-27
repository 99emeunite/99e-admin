import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../messages.dart';
import '../scope.dart';

/// What a month's calendar shows: its turns with their tasks, null until they are read, and the
/// unit's meetings; [error] and [meetingsError] say what could not be read.
typedef MonthData = ({
  PeriodTurns? turns,
  List<Meeting> meetings,
  String? error,
  String? meetingsError,
});

/// Reads what [month] holds, its turns again with each new [stamp], and builds on it.
class MonthLoader extends StatefulWidget {
  const MonthLoader({
    super.key,
    required this.month,
    required this.meetings,
    this.stamp,
    required this.builder,
  });

  /// Its first day.
  final DateTime month;

  /// Whether an administrator chose the calendar of the unit's meetings.
  final bool meetings;
  final Object? stamp;
  final Widget Function(BuildContext context, MonthData data) builder;

  @override
  State<MonthLoader> createState() => _MonthLoaderState();
}

class _MonthLoaderState extends State<MonthLoader> {
  PeriodTurns? _turns;
  String? _error;
  var _meetings = <Meeting>[];
  String? _meetingsError;

  @override
  void initState() {
    super.initState();
    _loadTurns();
    _loadMeetings();
  }

  @override
  void didUpdateWidget(MonthLoader old) {
    super.didUpdateWidget(old);
    if (old.month != widget.month) {
      _turns = null;
      _error = null;
      _meetings = [];
      _meetingsError = null;
      _loadTurns();
      _loadMeetings();
    } else if (old.stamp != widget.stamp) {
      _loadTurns();
    }
  }

  DateTime get _lastDay =>
      DateTime(widget.month.year, widget.month.month + 1, 0);

  Future<void> _loadTurns() async {
    final month = widget.month;
    PeriodTurns? turns;
    String? error;
    try {
      turns = await context.readApp.turnsBetween(month, _lastDay);
    } catch (e) {
      error = errorText(e);
    }
    // Another month may be shown meanwhile.
    if (!mounted || month != widget.month) return;
    setState(() {
      _turns = turns ?? _turns;
      _error = error;
    });
  }

  Future<void> _loadMeetings() async {
    if (!widget.meetings) return;
    final month = widget.month;
    var meetings = <Meeting>[];
    String? error;
    try {
      meetings = await context.readApp.meetings(month, _lastDay);
    } catch (e) {
      error = errorText(e);
    }
    if (!mounted || month != widget.month) return;
    setState(() {
      _meetings = meetings;
      _meetingsError = error;
    });
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, (
    turns: _turns,
    meetings: _meetings,
    error: _error,
    meetingsError: _meetingsError,
  ));
}
