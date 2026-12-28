import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'icons.dart';

/// One detail of someone on their page, that can be selected; [copy] adds a button that copies it.
class DetailRow extends StatelessWidget {
  const DetailRow(
    this.icon,
    this.text, {
    super.key,
    this.copy = false,
    this.trailing,
  });

  final AppIconData icon;
  final String text;
  final bool copy;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: AppIcon(icon),
    title: SelectableText(text),
    trailing: copy
        ? IconButton(
            tooltip: 'Copier',
            icon: const AppIcon(AppIcons.copy),
            onPressed: () => Clipboard.setData(ClipboardData(text: text)),
          )
        : trailing,
  );
}
