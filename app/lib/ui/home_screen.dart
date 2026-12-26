import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'dashed_border.dart';
import 'icons.dart';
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
            'Invitez les autres utilisateurs depuis le mode admin, par le bouton en haut à droite.',
          ),
        ],
        const SizedBox(height: 24),
        Align(
          alignment: narrow ? Alignment.topCenter : Alignment.topLeft,
          child: Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [for (final m in modules) _ModuleTile(module: m)],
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
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => context.go(module.path),
      child: SizedBox(
        width: 96,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            children: [
              DecoratedBox(
                decoration: ShapeDecoration(
                  shape: DashedBorder(
                    side: BorderSide(color: scheme.outline, width: 2),
                    radius: 32,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: DuoIcon(
                    module.icon,
                    size: 32,
                    color: scheme.onSurface,
                  ),
                ),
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
