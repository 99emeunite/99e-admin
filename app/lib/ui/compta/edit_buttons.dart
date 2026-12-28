import 'package:material_ui/material_ui.dart';

import '../icons.dart';

/// Beside a line of the books its treasurer may change.
Widget editButtons(String name, VoidCallback edit, VoidCallback delete) => Row(
  mainAxisSize: MainAxisSize.min,
  children: [
    IconButton(
      tooltip: 'Modifier $name',
      icon: const AppIcon(AppIcons.pencilSimple),
      onPressed: edit,
    ),
    IconButton(
      tooltip: 'Supprimer $name',
      icon: const AppIcon(AppIcons.trash),
      onPressed: delete,
    ),
  ],
);
