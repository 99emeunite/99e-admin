import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../rich_text.dart';

/// Opens the description of [task], which has one.
class TaskDescriptionButton extends StatelessWidget {
  const TaskDescriptionButton(this.task, {super.key});

  final Task task;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => showDialog<void>(
      context: context,
      builder: (_) => ScreenDialog(
        title: task.name,
        close: 'Fermer',
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: RichTextView(task.description!),
        ),
      ),
    ),
    child: const Text('Description'),
  );
}
