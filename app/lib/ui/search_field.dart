import 'package:material_ui/material_ui.dart';

import 'icons.dart';

/// Where a search is typed; [onChanged] also once it is cleared.
class SearchField extends StatelessWidget {
  const SearchField(
    this.controller, {
    super.key,
    required this.label,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String label;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    decoration: InputDecoration(
      labelText: label,
      prefixIcon: const DuoIcon(DuoIcons.magnifyingGlass),
      suffixIcon: controller.text.isEmpty
          ? null
          : IconButton(
              tooltip: 'Effacer',
              icon: const Icon(LineIcons.x),
              onPressed: () {
                controller.clear();
                onChanged();
              },
            ),
    ),
    onChanged: (_) => onChanged(),
  );
}
