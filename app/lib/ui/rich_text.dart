import 'package:fleather/fleather.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'icons.dart';

/// The controller of a [RichTextField] that starts with [text], as the server keeps it.
FleatherController richTextController(
  List<dynamic>? text,
) => FleatherController(
  document: text == null ? null : ParchmentDocument.fromJson(text),
  // Not fleather's own set, which also puts attributes the server refuses (server/rich-text.js),
  // and emojis.
  autoFormats: AutoFormats(
    autoFormats: const [AutoFormatLinks(), MarkdownLineShortcuts()],
  ),
);

/// The text of [controller] for the server; null for a blank one.
List<dynamic>? richTextOf(FleatherController controller) =>
    controller.document.toPlainText().trim().isEmpty
    ? null
    : controller.document.toJson() as List<dynamic>;

void _open(String? link) =>
    launchUrl(Uri.parse(link!), mode: LaunchMode.externalApplication);

class _Themed extends StatelessWidget {
  const _Themed({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    TextBlockTheme heading(TextStyle? style) => TextBlockTheme(
      style: DefaultTextStyle.of(context).style.merge(style),
      spacing: const VerticalSpacing(top: 8),
    );
    return FleatherTheme(
      data: FleatherThemeData.fallback(context).copyWith(
        heading1: heading(theme.textTheme.titleLarge),
        heading2: heading(theme.textTheme.titleMedium),
        heading3: heading(theme.textTheme.titleSmall),
        link: TextStyle(
          color: theme.colorScheme.secondary,
          decoration: TextDecoration.underline,
        ),
      ),
      child: child,
    );
  }
}

/// A text a member lays out as they write it, by the buttons above it.
class RichTextField extends StatefulWidget {
  const RichTextField({
    super.key,
    required this.controller,
    required this.label,
  });

  final FleatherController controller;
  final String label;

  @override
  State<RichTextField> createState() => _RichTextFieldState();
}

class _RichTextFieldState extends State<RichTextField> {
  final _editor = GlobalKey<EditorState>();
  final _focus = FocusNode();

  static final _buttons = [
    ('Gras', LineIcons.textB, ParchmentAttribute.bold),
    ('Italique', LineIcons.textItalic, ParchmentAttribute.italic),
    ('Souligné', LineIcons.textUnderline, ParchmentAttribute.underline),
    ('Titre', LineIcons.textH, ParchmentAttribute.h2),
    (
      'Liste à puces',
      LineIcons.listBullets,
      ParchmentAttribute.block.bulletList,
    ),
    (
      'Liste numérotée',
      LineIcons.listNumbers,
      ParchmentAttribute.block.numberList,
    ),
  ];

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Widget _button(String name, IconData icon, ParchmentAttribute attribute) =>
      ToggleStyleButton(
        attribute: attribute,
        icon: icon,
        controller: widget.controller,
        childBuilder: (context, _, icon, on, onPressed) {
          final scheme = Theme.of(context).colorScheme;
          return IconButton(
            tooltip: name,
            isSelected: on,
            style: IconButton.styleFrom(
              foregroundColor: on ? scheme.onPrimary : scheme.onSurface,
              backgroundColor: on ? scheme.primary : null,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            icon: Icon(icon),
            onPressed: onPressed,
          );
        },
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.label, style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        ListenableBuilder(
          listenable: _focus,
          builder: (_, child) => DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              border: _focus.hasFocus
                  ? Border.all(color: scheme.secondary, width: 2)
                  : Border.all(color: scheme.outline, width: 1.5),
              borderRadius: BorderRadius.circular(8),
            ),
            child: child,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FleatherToolbar(
                editorKey: _editor,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                children: [
                  for (final (name, icon, attribute) in _buttons)
                    _button(name, icon, attribute),
                ],
              ),
              const Divider(height: 1),
              Semantics(
                label: widget.label,
                child: _Themed(
                  // Fleather's own minHeight and maxHeight do nothing for an editor that scrolls.
                  // The buttons stay in view above a long text, the keyboard open on a phone.
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: 120,
                      maxHeight: 240,
                    ),
                    child: FleatherEditor(
                      controller: widget.controller,
                      editorKey: _editor,
                      focusNode: _focus,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      onLaunchUrl: _open,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A text written in a [RichTextField], to read.
class RichTextView extends StatefulWidget {
  const RichTextView(this.text, {super.key});

  final List<dynamic> text;

  @override
  State<RichTextView> createState() => _RichTextViewState();
}

class _RichTextViewState extends State<RichTextView> {
  late final _controller = richTextController(widget.text);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _Themed(
    child: FleatherEditor(
      controller: _controller,
      readOnly: true,
      showCursor: false,
      scrollable: false,
      onLaunchUrl: _open,
    ),
  );
}
