import 'dart:async';

import 'package:flutter/material.dart';

import 'icons.dart';
import 'scope.dart';

/// 13/12 à 14:05.
String _dayAndTime(DateTime d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)} à ${two(d.hour)}:${two(d.minute)}';
}

/// Above every page while the server does not answer: the pages are those the device kept, and
/// the server is asked again every few seconds.
class OfflineBanner extends StatefulWidget {
  const OfflineBanner({super.key, required this.child});

  final Widget child;

  @override
  State<OfflineBanner> createState() => _OfflineBannerState();
}

class _OfflineBannerState extends State<OfflineBanner> {
  Timer? _asking;

  static const _every = Duration(seconds: 15);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = context.app;
    if (!app.offline) {
      _asking?.cancel();
      _asking = null;
    } else {
      _asking ??= Timer.periodic(_every, (_) => app.reach());
    }
  }

  @override
  void dispose() {
    _asking?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final scheme = Theme.of(context).colorScheme;
    final since = app.keptSince;
    // The same widgets around the pages with and without the banner: they keep their state when
    // it comes and goes.
    return Column(
      children: [
        if (app.offline)
          Material(
            color: scheme.inverseSurface,
            child: SafeArea(
              bottom: false,
              // Not an InkWell: outside the pages, something to focus is measured, when the window
              // takes the focus, before anything is laid out.
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: app.reach,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        LineIcons.wifiSlash,
                        size: 18,
                        color: scheme.onInverseSurface,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          since == null
                              ? 'Hors ligne'
                              : 'Hors ligne · données du ${_dayAndTime(since)}',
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
            removeTop: app.offline,
            child: widget.child,
          ),
        ),
      ],
    );
  }
}

/// Reads its page again when the server answers after a time without a connection.
mixin ReloadsWhenBack<T extends StatefulWidget> on State<T> {
  late final Listenable _back = context.readApp.back;

  void reload();

  @override
  void initState() {
    super.initState();
    _back.addListener(reload);
  }

  @override
  void dispose() {
    _back.removeListener(reload);
    super.dispose();
  }
}
