import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'icons.dart';
import 'scope.dart';
import 'top_banner.dart';
import 'waiting_screen.dart';

/// 13/12 à 14:05.
String _dayAndTime(DateTime d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)} à ${two(d.hour)}:${two(d.minute)}';
}

/// Above every page while the server does not answer, or while something the member entered has
/// not reached it: the pages are then those the device kept, with what waits to be sent, and the
/// server is asked again every few seconds. Tapped, it asks at once and opens what waits
/// ([onWaiting]).
class OfflineBanner extends StatefulWidget {
  const OfflineBanner({
    super.key,
    required this.onWaiting,
    required this.child,
  });

  final VoidCallback onWaiting;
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
    // Also while something waits with the server answering: it may have told a write to come back.
    if (app.offline || app.waiting.any((w) => w.refused == null)) {
      _asking ??= Timer.periodic(_every, (_) => app.sendWaiting());
    } else {
      _asking?.cancel();
      _asking = null;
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
    final since = app.keptSince;
    final refused = app.waiting.where((w) => w.refused != null).length;
    final toSend = app.waiting.length - refused;
    final said = [
      if (app.offline)
        since == null
            ? 'Hors ligne'
            : 'Hors ligne · données du ${_dayAndTime(since)}',
      if (toSend > 0)
        app.offline
            ? '${entered(toSend)} en attente'
            : 'Envoi de ${entered(toSend)}…',
      if (refused > 0)
        refused == 1 ? '1 saisie refusée' : '$refused saisies refusées',
    ];
    return TopBanner(
      text: said.isEmpty ? null : said.join(' · '),
      icon: Icon(app.offline ? LineIcons.wifiSlash : LineIcons.arrowsClockwise),
      onTap: () {
        if (app.offline) app.reach();
        if (app.waiting.isNotEmpty) widget.onWaiting();
      },
      child: widget.child,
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
