import 'package:material_ui/material_ui.dart';

import '../messages.dart';
import '../scope.dart';

typedef _Choice = ({String sections, bool made, Future<int> Function() id});

/// The camp of the activity [activityId] of the schedule the member means to open: one of
/// [camps], each under the names of its sections, or that of one of [toPlan], the sections that
/// have none yet, made on the way. With several to choose from, asks which. Null when the member
/// gives up, or the camp could not be made.
Future<int?> scheduledCampId(
  BuildContext context, {
  required int activityId,
  List<({int id, String sections})> camps = const [],
  required List<({int id, String name})> toPlan,
}) async {
  final app = context.readApp;
  final choices = <_Choice>[
    for (final c in camps)
      (sections: c.sections, made: true, id: () async => c.id),
    for (final s in toPlan)
      (
        sections: s.name,
        made: false,
        id: () => app.scheduledCamp(activityId, s.id),
      ),
  ];
  final choice = switch (choices) {
    [final only] => only,
    _ => await showDialog<_Choice>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Quelle section ?'),
        children: [
          for (final c in choices)
            ListTile(
              title: Text(c.sections),
              subtitle: c.made ? null : const Text('Pas encore préparé'),
              onTap: () => Navigator.pop(context, c),
            ),
        ],
      ),
    ),
  };
  if (choice == null) return null;
  try {
    return await choice.id();
  } catch (e) {
    if (context.mounted) showError(context, e);
    return null;
  }
}
