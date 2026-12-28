import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../icons.dart';
import '../planning/month_grid.dart';
import '../planning/month_list.dart';
import '../rooms/event_colors.dart';
import 'task_icons.dart';

EventColors _colors(Task task, ColorScheme scheme) {
  final ground = taskColor(task.fixed, scheme);
  return (ground: ground, ink: inkOn(ground), outline: null);
}

Widget _icon(
  TaskTurn turn,
  Task task, {
  required double size,
  required Color color,
}) => turn.doneOn == null
    ? TaskPatch(taskIcon(task.fixed), size: size)
    : Icon(LineIcons.check, size: size, color: color);

/// A turn on the grid, in the colour of its task: the name of its section.
MonthMark turnMark(TaskTurn turn, Task task, ColorScheme scheme) {
  final colors = _colors(task, scheme);
  return MonthMark(
    days: turn.shownOn,
    colors: colors,
    leading: (size) => _icon(turn, task, size: size, color: colors.ink),
    text: turn.section,
    said:
        '${task.name}, ${turn.section}${turn.doneOn == null ? '' : ', faite'}',
  );
}

/// A turn in the list, in the colour of its task: its section, then the task. A tap opens it on
/// its [details], given while it is open.
class TurnBar extends StatelessWidget {
  const TurnBar({
    super.key,
    required this.turn,
    required this.task,
    required this.onTap,
    this.details,
  });

  final TaskTurn turn;
  final Task task;
  final VoidCallback onTap;
  final Widget? details;

  @override
  Widget build(BuildContext context) {
    final colors = _colors(task, Theme.of(context).colorScheme);
    return EventBar(
      colors: colors,
      leading: _icon(turn, task, size: 20, color: colors.ink),
      title: turn.section,
      detail: '${task.name}${turn.doneOn == null ? '' : ' · faite'}',
      onTap: onTap,
      details: details,
    );
  }
}
