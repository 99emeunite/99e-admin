import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'icons.dart';
import 'scope.dart';
import 'top_banner.dart';

/// Above every page once the server has another version of the web app than the one that runs,
/// asked each time the member comes back to it; tapped, it opens that version. Not while offline:
/// the browser would open the one it kept.
class NewVersionBanner extends StatefulWidget {
  const NewVersionBanner({super.key, required this.child});

  final Widget child;

  @override
  State<NewVersionBanner> createState() => _NewVersionBannerState();
}

class _NewVersionBannerState extends State<NewVersionBanner> {
  late final AppLifecycleListener _lifecycle;
  var _opening = false;

  @override
  void initState() {
    super.initState();
    final app = context.readApp;
    _lifecycle = AppLifecycleListener(onResume: app.checkVersion);
    unawaited(app.checkVersion());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    if (_opening) return;
    setState(() => _opening = true);
    await context.readApp.webVersion!.openLatest();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    return TopBanner(
      text: !app.outdated || app.offline
          ? null
          : _opening
          ? 'Chargement de la nouvelle version…'
          : 'Nouvelle version disponible · Recharger',
      icon: const Icon(LineIcons.arrowsClockwise),
      onTap: _open,
      child: widget.child,
    );
  }
}
