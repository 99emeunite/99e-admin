import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import 'dialogs.dart';
import 'icons.dart';
import 'messages.dart';
import 'scope.dart';
import 'top_banner.dart';

/// Once the administrator confirms, [open] puts the account of [name] in place of their own, on its
/// home page. [before] is what else it does, told first.
Future<void> openAccount(
  BuildContext context, {
  required String name,
  String before = '',
  required Future<void> Function(AppState app) open,
}) async {
  if (!await confirm(
    context,
    title: 'Ouvrir le compte de $name ?',
    message:
        '${before}Tu verras 99e Admin comme cette personne, avec ses droits. Ce que tu y feras sera enregistré à son nom.',
    action: 'Ouvrir son compte',
  )) {
    return;
  }
  if (!context.mounted) return;
  final router = GoRouter.of(context);
  try {
    await open(context.readApp);
    router.go('/');
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}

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
