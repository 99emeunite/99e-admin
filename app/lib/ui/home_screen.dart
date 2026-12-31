import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import 'modules.dart';
import 'scope.dart';
import 'shell.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Left open in the morning, the app may come back to the front in the evening.
    _lifecycle = AppLifecycleListener(onResume: () => setState(() {}));
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final user = app.user!;
    final hour = app.now().hour;
    final greeting = hour >= 5 && hour < 18 ? 'Bonjour' : 'Bonsoir';
    final theme = Theme.of(context);
    final narrow = MediaQuery.sizeOf(context).width < 600;
    return LayoutBuilder(
      builder: (_, box) => CustomScrollView(
        slivers: [
          SliverPadding(
            padding: EdgeInsets.symmetric(
              vertical: 16,
              horizontal: pageMargin(box.maxWidth),
            ),
            sliver: SliverList.list(
              children: [
                Text(
                  '$greeting ${user.totem ?? user.name}',
                  style: theme.textTheme.headlineSmall,
                ),
                if (user.isAdmin) ...[
                  const SizedBox(height: 8),
                  const Text(
                    'Invite les autres utilisateurs depuis le mode admin, par le bouton en haut à droite.',
                  ),
                ],
                const SizedBox(height: 24),
                Align(
                  alignment: narrow ? Alignment.topCenter : Alignment.topLeft,
                  child: _ModuleGrid(user: user),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The modules of [user] in rows of as many as the page is wide.
class _ModuleGrid extends StatelessWidget {
  const _ModuleGrid({required this.user});

  final User user;

  static const _tile = 96.0;
  static const _between = 16.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, box) {
      final shown = modulesOf(user).toList();
      final columns = ((box.maxWidth + _between) ~/ (_tile + _between)).clamp(
        1,
        shown.length,
      );
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var from = 0; from < shown.length; from += columns) ...[
            if (from > 0) const SizedBox(height: _between),
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, m)
                    in shown.skip(from).take(columns).indexed) ...[
                  if (i > 0) const SizedBox(width: _between),
                  _ModuleTile(module: m),
                ],
              ],
            ),
          ],
        ],
      );
    },
  );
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
