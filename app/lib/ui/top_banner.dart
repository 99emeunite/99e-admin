import 'package:material_ui/material_ui.dart';

/// [child], the pages, under a line that says [text] and is tapped as a whole; null shows none.
class TopBanner extends StatelessWidget {
  const TopBanner({
    super.key,
    required this.text,
    required this.icon,
    required this.onTap,
    required this.child,
  });

  final String? text;
  final Widget icon;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // The same widgets around the pages with and without the banner: they keep their state when
    // it comes and goes.
    return Column(
      children: [
        if (text case final text?)
          Material(
            color: scheme.inverseSurface,
            child: SafeArea(
              bottom: false,
              // Not an InkWell: outside the pages, something to focus is measured, when the window
              // takes the focus, before anything is laid out.
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      IconTheme(
                        data: IconThemeData(
                          size: 18,
                          color: scheme.onInverseSurface,
                        ),
                        child: icon,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          text,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: scheme.onInverseSurface),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        Expanded(
          // The banner has taken the room of the status bar: a page's own bar starts under it.
          child: MediaQuery.removePadding(
            context: context,
            removeTop: text != null,
            child: child,
          ),
        ),
      ],
    );
  }
}
