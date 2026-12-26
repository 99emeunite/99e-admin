import 'package:flutter/widgets.dart';

import 'dialogs.dart';
import 'scope.dart';

/// What waits to be sent stays on the device, for the day the member signs in on it again.
Future<void> signOut(BuildContext context) async {
  final app = context.readApp;
  final waiting = app.waiting.length;
  if (waiting > 0 &&
      !await confirm(
        context,
        title: 'Se déconnecter ?',
        message: waiting == 1
            ? 'Une saisie attend d’être envoyée : elle restera sur cet appareil, et partira quand vous vous y reconnecterez.'
            : '$waiting saisies attendent d’être envoyées : elles resteront sur cet appareil, et partiront quand vous vous y reconnecterez.',
        action: 'Se déconnecter',
      )) {
    return;
  }
  await app.logout();
}
