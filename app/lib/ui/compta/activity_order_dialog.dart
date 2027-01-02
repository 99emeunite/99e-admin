import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../scope.dart';

/// The activities of [books], to drag into the order its section wants them in; pops true once
/// saved.
class ActivityOrderDialog extends StatefulWidget {
  const ActivityOrderDialog({super.key, required this.books});

  final SectionBooks books;

  @override
  State<ActivityOrderDialog> createState() => _ActivityOrderDialogState();
}

class _ActivityOrderDialogState extends State<ActivityOrderDialog>
    with SavesForm {
  late final _activities = [...widget.books.activities];

  void _save() {
    final app = context.readApp;
    save(
      () => app.orderActivities(widget.books.section.id, widget.books.year.id, [
        for (final a in _activities) a.id,
      ]),
    );
  }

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
          Text(
            'Glisse les activités de ${widget.books.section.name} dans l’ordre voulu. L’export en PDF le suit aussi.',
          ),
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
