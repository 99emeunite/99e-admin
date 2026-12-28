import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'modules.dart';
import 'scope.dart';
import 'shell.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.app.user!;
    final theme = Theme.of(context);
    final narrow = MediaQuery.sizeOf(context).width < 600;
    return PageBody(
      children: [
        Text('Bonjour ${user.name}', style: theme.textTheme.headlineSmall),
        if (user.isAdmin) ...[
          const SizedBox(height: 8),
          const Text(
            'Invite les autres utilisateurs depuis le mode admin, par le bouton en haut à droite.',
          ),
        ],
        const SizedBox(height: 24),
        Align(
          alignment: narrow ? Alignment.topCenter : Alignment.topLeft,
          child: Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [for (final m in modulesOf(user)) _ModuleTile(module: m)],
          ),
        ),
      ],
    );
  }
}

class _ModuleTile extends StatelessWidget {
  const _ModuleTile({required this.module});

  final Module module;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => context.go(module.path),
      child: SizedBox(
        width: 96,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            children: [
              SvgPicture.asset(
                module.crest,
                width: 72,
                height: 72,
                excludeFromSemantics: true,
              ),
              const SizedBox(height: 8),
              Text(module.name, textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}
