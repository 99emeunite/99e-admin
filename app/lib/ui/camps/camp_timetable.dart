import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../scope.dart';
import 'camp_dialogs.dart';
import 'camp_pass.dart';

/// What is planned on [day] of a camp, or in its day type [dayTypeId], by hour. For its organizers,
/// an activity opens at a tap, to be changed or deleted, an eye tells whether the participants see
/// it and shows it to them or hides it ([onPublish], for a day), and a button adds one, beside
/// [actions]. [onChanged]: once the planning is no longer the one shown.
class CampTimetable extends StatelessWidget {
  const CampTimetable({
    super.key,
    required this.planning,
    this.day,
    this.dayTypeId,
    this.actions = const [],
    this.onPublish,
    required this.onChanged,
  });

  final CampPlanning planning;
  final DateTime? day;
  final int? dayTypeId;
  final List<Widget> actions;
  final void Function(CampActivity activity, bool published)? onPublish;
  final VoidCallback onChanged;

  List<CampActivity> get _activities => [
    for (final a in planning.activities)
      if (day == null ? a.dayTypeId == dayTypeId : a.day == day) a,
  ];

  Future<void> _edit(BuildContext context, [CampActivity? activity]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => CampActivityDialog(
        camp: planning.camp,
        leaders: planning.leaders,
        activity: activity,
        day: day,
        dayTypeId: dayTypeId,
        after: _activities,
      ),
    );
    if (saved == true) onChanged();
  }

  Future<void> _open(BuildContext context, CampActivity activity) async {
    final action = await showDialog<CampActivityAction>(
      context: context,
      builder: (_) => CampActivityView(activity, publishes: onPublish != null),
    );
    if (!context.mounted) return;
    switch (action) {
      case CampActivityAction.edit:
        await _edit(context, activity);
      case CampActivityAction.delete:
        final sure = await confirm(
          context,
          title: 'Supprimer « ${activity.title} » ?',
          message: switch (activity.day) {
            final day? =>
              'L’activité du ${frDate(day)} à ${activity.startsAt} quitte le planning.',
            null =>
              'L’activité quitte la journée type ; les jours où elle a été appliquée la gardent.',
          },
          action: 'Supprimer',
        );
        if (!sure || !context.mounted) return;
        try {
          await context.readApp.deleteCampActivity(
            planning.camp.id,
            activity.id,
          );
        } catch (e) {
          if (context.mounted) showError(context, e);
        }
        onChanged();
      case null:
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final organizes = planning.camp.organizes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Not a ListTile: one of a single line is too low for the two hours.
        for (final a in _activities)
          InkWell(
            onTap: organizes ? () => _open(context, a) : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 64,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(a.startsAt, style: theme.textTheme.titleMedium),
                        if (a.endsAt case final end?)
                          Text(end, style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(a.title, style: theme.textTheme.bodyLarge),
                        if ([?a.place, ...a.leaders.map((l) => l.name)]
                            case final about when about.isNotEmpty)
                          Text(
                            about.join(' · '),
                            style: theme.textTheme.bodySmall,
                          ),
                        if (passWords(a) case final words when words.isNotEmpty)
                          Text(
                            words.join(' · '),
                            style: theme.textTheme.bodySmall,
                          ),
                      ],
                    ),
                  ),
                  if (onPublish case final publish? when organizes)
                    IconButton(
                      tooltip: a.published
                          ? 'Ne plus publier : ${a.title}'
                          : 'Publier : ${a.title}',
                      icon: AppIcon(
                        a.published ? AppIcons.eye : AppIcons.eyeSlash,
                      ),
                      onPressed: () => publish(a, !a.published),
                    ),
                ],
              ),
            ),
          ),
        if (organizes) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                icon: const Icon(LineIcons.plus),
                label: const Text('Ajouter une activité'),
                onPressed: () => _edit(context),
              ),
              ...actions,
            ],
          ),
        ],
      ],
    );
  }
}
