import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../icons.dart';

/// [activities] to drag into another order, which [save] gets their ids in; pops true once saved.
class ActivityOrderDialog extends StatefulWidget {
  const ActivityOrderDialog({
    super.key,
    required this.activities,
    required this.hint,
    required this.save,
  });

  final List<Activity> activities;
  final String hint;
  final Future<void> Function(List<int> ids) save;

  @override
  State<ActivityOrderDialog> createState() => _ActivityOrderDialogState();
}

class _ActivityOrderDialogState extends State<ActivityOrderDialog>
    with SavesForm {
  late final _activities = [...widget.activities];

  void _save() => save(() => widget.save([for (final a in _activities) a.id]));

  @override
  Widget build(BuildContext context) => ScreenDialog(
    title: 'Ordre des activités',
    actions: [
      FilledButton(
        onPressed: busy ? null : _save,
        child: const Text('Enregistrer'),
      ),
    ],
    body: ReorderableListView(
      padding: const EdgeInsets.all(16),
      // Those by default need a long press on a phone.
      buildDefaultDragHandles: false,
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (error != null) FormError(error!),
          Text(widget.hint),
          const SizedBox(height: 8),
        ],
      ),
      onReorderItem: (from, to) =>
          setState(() => _activities.insert(to, _activities.removeAt(from))),
      children: [
        for (final (i, a) in _activities.indexed)
          ListTile(
            key: ValueKey(a.id),
            contentPadding: EdgeInsets.zero,
            leading: AppIcon(
              a.common ? AppIcons.circlesThree : AppIcons.calendarBlank,
            ),
            title: Text(a.name),
            trailing: ReorderableDragStartListener(
              index: i,
              child: const MouseRegion(
                cursor: SystemMouseCursors.grab,
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Icon(LineIcons.dotsSixVertical),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
