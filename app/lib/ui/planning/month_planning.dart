import 'package:material_ui/material_ui.dart';

import '../shell.dart';
import 'month_grid.dart';
import 'month_list.dart';
import 'month_loader.dart';

/// A page that holds a [MonthPlanning]: not a list, as every row is built, for a tap on the grid to
/// bring any into view.
class PlanningPage extends StatelessWidget {
  const PlanningPage({
    super.key,
    required this.onRefresh,
    required this.children,
  });

  final RefreshCallback onRefresh;

  /// Each with its own margin at the sides.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: onRefresh,
    child: SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: PageWidth(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );
}

/// What the list shows, as a [bar], on its first day of the month; it goes on until [toDay].
typedef PlannedBar = ({DateTime fromDay, DateTime toDay, Widget bar});

/// The month of [data], on a grid if the member has it ([grid]), then in a list, each day with the
/// unit's meetings, then with what the module plans: its [marks] on the grid, its [bars] in the
/// list. What stands [apart], whatever its month, is above the list.
class MonthPlanning extends StatefulWidget {
  const MonthPlanning({
    super.key,
    required this.month,
    required this.today,
    required this.grid,
    required this.data,
    required this.marks,
    required this.bars,
    required this.apart,
    required this.empty,
  });

  /// Its first day.
  final DateTime month;
  final DateTime today;
  final bool grid;
  final MonthData<Object> data;
  final List<MonthMark> marks;
  final List<PlannedBar> bars;
  final List<Widget> apart;

  /// What the month says when it holds nothing.
  final String empty;

  @override
  State<MonthPlanning> createState() => _MonthPlanningState();
}

class _MonthPlanningState extends State<MonthPlanning> {
  /// The rows of the list, by their day, for a tap on the grid to bring one into view.
  final _rows = <DateTime, GlobalKey>{};

  @override
  void didUpdateWidget(MonthPlanning old) {
    super.didUpdateWidget(old);
    if (old.month != widget.month) _rows.clear();
  }

  @override
  Widget build(BuildContext context) {
    final MonthPlanning(:month, :data) = widget;
    final error = TextStyle(color: Theme.of(context).colorScheme.error);

    final days = <DateTime, ({List<Widget> bars, DateTime until})>{};
    for (final (:fromDay, :toDay, :bar) in [
      for (final meeting in data.meetings)
        (
          fromDay: meeting.fromDay,
          toDay: meeting.toDay,
          bar: MeetingBar(meeting),
        ),
      ...widget.bars,
    ]) {
      final day = fromDay.isBefore(month) ? month : fromDay;
      final held = days[day];
      days[day] = (
        bars: [...?held?.bars, bar],
        until: held != null && held.until.isAfter(toDay) ? held.until : toDay,
      );
    }
    final listed = days.keys.toList()..sort();

    // The row of the day itself, or the one of what goes on until then.
    VoidCallback? onDay(DateTime day) {
      final row = listed
          .where((d) => !d.isAfter(day) && !days[d]!.until.isBefore(day))
          .lastOrNull;
      return row == null
          ? null
          : () => Scrollable.ensureVisible(
              _rows[row]!.currentContext!,
              duration: const Duration(milliseconds: 300),
            );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.grid)
          // A phone's days are narrow for a section's name: the grid goes nearer the edges.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: MonthGrid(
              month: month,
              today: widget.today,
              marks: widget.marks,
              meetings: data.meetings,
              onDay: onDay,
            ),
          ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (data.error case final message?) Text(message, style: error),
              if (data.meetingsError case final message?)
                Text('Les réunions ne s’affichent pas. $message', style: error),
              if (widget.apart.isNotEmpty) ...[
                ...widget.apart,
                const Divider(height: 16),
              ],
              if (data.planned == null && data.error == null)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (data.planned != null &&
                  listed.isEmpty &&
                  widget.apart.isEmpty)
                Text(widget.empty),
              for (final day in listed)
                DayRow(
                  key: _rows.putIfAbsent(day, GlobalKey.new),
                  day: day,
                  until: days[day]!.until.isAfter(day)
                      ? days[day]!.until
                      : null,
                  children: days[day]!.bars,
                ),
            ],
          ),
        ),
      ],
    );
  }
}
