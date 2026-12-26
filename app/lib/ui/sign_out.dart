import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../data/app_state.dart';
import 'dialogs.dart';
import 'scope.dart';

String signOutLabel(AppState app) =>
    app.impersonating ? 'Revenir à mon compte' : 'Se déconnecter';

/// What waits to be sent stays on the device, for the day the member signs in on it again. An
/// administrator signed in as a member is back on that member's page.
Future<void> signOut(BuildContext context) async {
  final app = context.readApp;
  final router = GoRouter.of(context);
  final member = app.impersonating ? app.user! : null;
  final waiting = app.waiting.length;
  final then = member == null
      ? 'quand vous vous y reconnecterez'
      : 'quand le compte de ${member.name} y sera rouvert';
  if (waiting > 0 &&
      !await confirm(
        context,
        title: '${signOutLabel(app)} ?',
        message: waiting == 1
            ? 'Une saisie attend d’être envoyée : elle restera sur cet appareil, et partira $then.'
            : '$waiting saisies attendent d’être envoyées : elles resteront sur cet appareil, et partiront $then.',
        action: signOutLabel(app),
      )) {
    return;
  }
  await app.logout();
  if (member != null) router.go('/admin/users/${member.id}');
}
