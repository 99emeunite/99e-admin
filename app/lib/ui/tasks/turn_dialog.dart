import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../messages.dart';
import '../scope.dart';
import 'task_days.dart';
import 'task_texts.dart';

/// Changes the days [turn] may be done on, on another weekday than its [task]'s too. Pops true
/// once saved.
class TurnDaysDialog extends StatefulWidget {
  const TurnDaysDialog({
    super.key,
    required this.page,
    required this.turn,
    required this.task,
  });

  final TasksPage page;
  final TaskTurn turn;
  final Task task;

  @override
  State<TurnDaysDialog> createState() => _TurnDaysDialogState();
}

class _TurnDaysDialogState extends State<TurnDaysDialog> {
  late var _fromDay = widget.turn.fromDay;
  late var _toDay = widget.turn.toDay;

  /// 0 for any day; of no effect on a turn of one day, done on that day whatever it is.
  late var _weekday = widget.turn.weekday ?? 0;
  late final _skipped = {...widget.turn.skippedDays};
  var _busy = false;
  String? _error;

  bool get _oneDay => _fromDay == _toDay;

  int? get _on => switch (_weekday) {
    0 => null,
    _ when _oneDay => _fromDay.weekday,
    final day => day,
  };

  List<DateTime> get _days => daysBetween(_fromDay, _toDay, _on);

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.readApp.changeTurnDays(
        widget.turn.id,
        weekday: _on,
        fromDay: _fromDay,
        toDay: _toDay,
        skippedDays: _days.where(_skipped.contains).toList(),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FormDialog(
      title: 'Dates',
      save: !_busy && !_days.every(_skipped.contains) ? _save : null,
      children: [
        if (_error != null) ...[
          Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          const SizedBox(height: 16),
        ],
        Text('${widget.task.name}, ${widget.turn.section}'),
        const SizedBox(height: 16),
        if (!_oneDay) ...[
          WeekdayField(
            value: _weekday,
            onChanged: (d) => setState(() => _weekday = d),
          ),
          const SizedBox(height: 8),
        ],
        PeriodField(
          page: widget.page,
          from: _fromDay,
          to: _toDay,
          days: _days,
          skipped: _skipped,
          // Either day brings the other along, for a turn of one day to move in one go.
          onFrom: (day) => setState(() {
            _fromDay = day;
            if (_toDay.isBefore(day)) _toDay = day;
          }),
          onTo: (day) => setState(() {
            _toDay = day;
            if (_fromDay.isAfter(day)) _fromDay = day;
          }),
          onToggle: (day) => setState(() {
            if (!_skipped.remove(day)) _skipped.add(day);
          }),
        ),
        const SizedBox(height: 8),
        Text(
          '${_oneDay ? '' : 'La section fait la tâche une seule fois, un des jours encadrés. '}Les autres tours de la tâche ne changent pas.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        Text(toldLater, style: theme.textTheme.bodySmall),
      ],
    );
  }
}
