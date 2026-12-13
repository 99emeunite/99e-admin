import 'package:flutter/material.dart';

import 'scope.dart';
import 'shell.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.app.user!;
    final theme = Theme.of(context);
    return PageBody(
      children: [
        Text('Bonjour ${user.name}', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 8),
        Text(
          user.isAdmin
              ? 'Invitez les autres membres depuis « Invitations » : chacun crée son compte avec le code reçu.'
              : 'Votre compte est prêt.',
        ),
      ],
    );
  }
}
