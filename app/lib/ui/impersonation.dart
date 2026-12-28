import 'package:material_ui/material_ui.dart';

import 'icons.dart';
import 'scope.dart';
import 'top_banner.dart';

/// Above every page while an administrator is signed in as a member; tapped, they come back to
/// their own account ([onLeave]).
class ImpersonationBanner extends StatelessWidget {
  const ImpersonationBanner({
    super.key,
    required this.onLeave,
    required this.child,
  });

  final VoidCallback onLeave;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    return TopBanner(
      text: app.impersonating
          ? 'Compte de ${app.user!.name} · Revenir à mon compte'
          : null,
      icon: const AppIcon(AppIcons.user),
      onTap: onLeave,
      child: child,
    );
  }
}
