import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../messages.dart';
import 'task_calendar.dart';

/// The weekday a task is done on, 0 for any day.
class WeekdayField extends StatelessWidget {
  const WeekdayField({super.key, required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<int>(
    initialValue: value,
    isExpanded: true,
    decoration: const InputDecoration(labelText: 'Jour'),
    items: [
      for (var d = 1; d <= 7; d++)
        DropdownMenuItem(value: d, child: Text('Le ${frWeekday(d)}')),
      const DropdownMenuItem(value: 0, child: Text('N’importe quel jour')),
    ],
    onChanged: (d) => onChanged(d!),
  );
}

/// The period from [from] to [to], then its [days] on a [TaskCalendar].
class PeriodField extends StatelessWidget {
  const PeriodField({
    super.key,
    required this.page,
    required this.from,
    required this.to,
    required this.days,
    required this.skipped,
    required this.onFrom,
    required this.onTo,
    required this.onToggle,
    this.meetingDays,
    this.onMeetingDay,
  });

  final TasksPage page;
  final DateTime from;
  final DateTime to;
  final List<DateTime> days;
  final Set<DateTime> skipped;
  final ValueChanged<DateTime> onFrom;
  final ValueChanged<DateTime> onTo;
  final ValueChanged<DateTime> onToggle;
  final Set<DateTime>? meetingDays;
  final ValueChanged<DateTime>? onMeetingDay;

  Future<void> _pick(
    BuildContext context,
    DateTime at,
    ValueChanged<DateTime> set,
  ) async {
    final today = page.today;
    // Four weeks back, the longest turn: a period may start with a turn under way.
    final earliest = DateTime(today.year, today.month, today.day - 28);
    final day = await showDatePicker(
      context: context,
      initialDate: at,
      // A turn late since longer has its own first day.
      firstDate: at.isBefore(earliest) ? at : earliest,
      lastDate: DateTime(today.year + 2, 12, 31),
    );
    if (day != null) set(day);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Text('Du'),
          OutlinedButton(
            onPressed: () => _pick(context, from, onFrom),
            child: Text(frDate(from)),
          ),
          const Text('au'),
          OutlinedButton(
            onPressed: () => _pick(context, to, onTo),
            child: Text(frDate(to)),
          ),
        ],
      ),
      if (to.isBefore(from))
        Text(
          'La fin doit venir après le début.',
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        )
      else
        TaskCalendar(
          from: from,
          to: to,
          today: page.today,
          days: days,
          skipped: skipped,
          meetingsLinked: page.meetingsLinked,
          onToggle: onToggle,
          meetingDays: meetingDays,
          onMeetingDay: onMeetingDay,
        ),
    ],
  );
}
