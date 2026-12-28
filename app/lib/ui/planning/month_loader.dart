import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../messages.dart';
import '../scope.dart';

/// What a month's calendar shows: what its module plans, null until it is read, and the unit's
/// meetings; [error] and [meetingsError] say what could not be read.
typedef MonthData<T> = ({
  T? planned,
  List<Meeting> meetings,
  String? error,
  String? meetingsError,
});

/// Reads what [month] holds, what is planned again with each new [stamp], and builds on it.
class MonthLoader<T> extends StatefulWidget {
  const MonthLoader({
    super.key,
    required this.month,
    required this.read,
    required this.meetings,
    this.stamp,
    required this.builder,
  });

  /// Its first day.
  final DateTime month;

  /// What the module plans from a day to another.
  final Future<T> Function(DateTime fromDay, DateTime toDay) read;

  /// Whether an administrator chose the calendar of the unit's meetings.
  final bool meetings;
  final Object? stamp;
  final Widget Function(BuildContext context, MonthData<T> data) builder;

  @override
  State<MonthLoader<T>> createState() => _MonthLoaderState();
}

class _MonthLoaderState<T> extends State<MonthLoader<T>> {
  T? _planned;
  String? _error;
  var _meetings = <Meeting>[];
  String? _meetingsError;

  @override
  void initState() {
    super.initState();
    _loadPlanned();
    _loadMeetings();
  }

  @override
  void didUpdateWidget(MonthLoader<T> old) {
    super.didUpdateWidget(old);
    if (old.month != widget.month) {
      _planned = null;
      _error = null;
      _meetings = [];
      _meetingsError = null;
      _loadPlanned();
      _loadMeetings();
    } else if (old.stamp != widget.stamp) {
      _loadPlanned();
    }
  }

  DateTime get _lastDay =>
      DateTime(widget.month.year, widget.month.month + 1, 0);

  Future<void> _loadPlanned() async {
    final month = widget.month;
    T? planned;
    String? error;
    try {
      planned = await widget.read(month, _lastDay);
    } catch (e) {
      error = errorText(e);
    }
    // Another month may be shown meanwhile.
    if (!mounted || month != widget.month) return;
    setState(() {
      _planned = planned ?? _planned;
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
    planned: _planned,
    meetings: _meetings,
    error: _error,
    meetingsError: _meetingsError,
  ));
}
