import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../messages.dart';
import '../scope.dart';
import 'activity_dialog.dart';
import 'edit_buttons.dart';

/// A section's activities of a scout year: its treasurers define its own, the unit staff's the
/// common ones.
class SectionActivities extends StatelessWidget {
  const SectionActivities({
    super.key,
    required this.section,
    required this.year,
    required this.activities,
    required this.canWrite,
    required this.onChanged,
  });

  final Section section;
  final ScoutYear year;

  /// Those of [section] in [year].
  final List<Activity> activities;
  final bool canWrite;
  final Future<void> Function() onChanged;

  Future<void> _edit(BuildContext context, [Activity? activity]) async {
    final app = context.readApp;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => ActivityDialog(
        title: activity == null
            ? 'Nouvelle activité de ${section.name}'
            : 'Modifier l’activité',
        year: year,
        activity: activity,
        save: (name, _) => activity == null
            ? app.addActivity(section.id, year.id, name)
            : app.updateActivity(activity.id, name),
      ),
    );
    if (saved == true) await onChanged();
  }

  Future<void> _delete(BuildContext context, Activity activity) async {
    if (!await confirm(
      context,
      title: 'Supprimer l’activité ${activity.name} ?',
      message:
          'Elle disparaîtra de la comptabilité de la section ${section.name}.',
      action: 'Supprimer',
    )) {
      return;
    }
    if (!context.mounted) return;
    try {
      await context.readApp.deleteActivity(activity.id);
      await onChanged();
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (activities.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Text('Aucune activité.'),
        ),
      for (final a in activities)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(a.common ? Icons.diversity_3_outlined : Icons.event),
          title: Text(a.name),
          subtitle: a.common ? const Text('Activité commune') : null,
          trailing: a.canEdit && !a.common
              ? editButtons(
                  a.name,
                  () => _edit(context, a),
                  () => _delete(context, a),
                )
              : null,
        ),
      if (canWrite)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(Icons.add),
            label: Text('Ajouter une activité à ${section.name}'),
            onPressed: () => _edit(context),
          ),
        ),
    ],
  );
}
