import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../icons.dart';
import '../messages.dart';
import '../rooms/event_colors.dart';
import 'task_icons.dart';
import 'task_texts.dart';

const _corners = BorderRadius.all(Radius.circular(6));

/// A day of the planning's list: its name at the left, then what it holds. [until]: the last day
/// of what goes on after it; [inMonth] is false for a day of another month than the one shown,
/// which then names its own.
class DayRow extends StatelessWidget {
  const DayRow({
    super.key,
    required this.day,
    this.until,
    this.inMonth = true,
    this.color,
    required this.children,
  });

  final DateTime day;
  final DateTime? until;
  final bool inMonth;
  final Color? color;
  final List<Widget> children;

  static String _weekday(DateTime day) =>
      frWeekday(day.weekday).substring(0, 3);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall?.copyWith(
      color: color ?? theme.colorScheme.onSurfaceVariant,
      height: 1.2,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 48,
            child: Semantics(
              label: frDayDate(day),
              excludeSemantics: true,
              child: Column(
                children: [
                  Text(_weekday(day).toUpperCase(), style: small),
                  Text(
                    '${day.day}',
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: color,
                      height: 1.1,
                    ),
                  ),
                  if (!inMonth) Text(frShortMonth(day.month), style: small),
                  if (until case final last?)
                    Text(
                      DateUtils.isSameMonth(last, day)
                          ? '→ ${_weekday(last)} ${last.day}'
                          : '→ ${last.day} ${frShortMonth(last.month)}',
                      softWrap: false,
                      overflow: TextOverflow.visible,
                      style: small?.copyWith(fontSize: 11),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 4,
              children: children,
            ),
          ),
        ],
      ),
    );
  }
}

/// A meeting in the list: its label, its hours or its days, and whom it is for.
class MeetingBar extends StatelessWidget {
  const MeetingBar(this.meeting, {super.key});

  final Meeting meeting;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = meetingColors(meeting, theme.colorScheme);
    final detail = meetingDetail(meeting);
    return Container(
      constraints: const BoxConstraints(minHeight: 40),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colors.ground,
        borderRadius: _corners,
        border: colors.outlined
            ? Border.all(color: colors.ink, width: 1.5)
            : null,
      ),
      child: Row(
        children: [
          if (meeting.souperOf case final section?) ...[
            Image.asset(section.branch.logo, width: 24, height: 24),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Text.rich(
              TextSpan(
                text: meetingLabel(meeting),
                style: theme.textTheme.titleSmall?.copyWith(color: colors.ink),
                children: [
                  if (detail.isNotEmpty)
                    TextSpan(
                      text: '  $detail',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.ink,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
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
    final theme = Theme.of(context);
    final ground = taskColor(task.fixed, theme.colorScheme);
    final ink = inkOn(ground);
    final bar = Material(
      color: ground,
      borderRadius: _corners,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            children: [
              Icon(
                turn.doneOn == null
                    ? taskIcon(task.fixed).line
                    : LineIcons.check,
                size: 20,
                color: ink,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text.rich(
                  TextSpan(
                    text: turn.section,
                    style: theme.textTheme.titleSmall?.copyWith(color: ink),
                    children: [
                      TextSpan(
                        text:
                            '  ${task.name}${turn.doneOn == null ? '' : ' · faite'}',
                        style: theme.textTheme.bodyMedium?.copyWith(color: ink),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (details == null) return bar;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: _corners,
        border: Border.all(color: ground, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          bar,
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
            child: details,
          ),
        ],
      ),
    );
  }
}
