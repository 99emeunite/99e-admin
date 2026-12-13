import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/app_info.dart';
import 'scope.dart';

typedef _Destination = ({String path, IconData icon, String label});

/// The frame around every page once signed in: a bar of destinations at the bottom on a phone, at
/// the side on a wider screen.
class Shell extends StatelessWidget {
  const Shell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  static const _home = (path: '/', icon: Icons.home_outlined, label: 'Accueil');
  static const _members = (
    path: '/admin/members',
    icon: Icons.group_outlined,
    label: 'Membres',
  );
  static const _invites = (
    path: '/admin/invites',
    icon: Icons.mail_outline,
    label: 'Invitations',
  );
  static const _account = (
    path: '/account',
    icon: Icons.person_outline,
    label: 'Mon compte',
  );

  @override
  Widget build(BuildContext context) {
    final admin = context.app.user?.isAdmin ?? false;
    final List<_Destination> destinations = [
      _home,
      if (admin) ...[_members, _invites],
      _account,
    ];
    final selected = destinations.indexWhere((d) => d.path == location);
    void go(int i) => context.go(destinations[i].path);
    final wide = MediaQuery.sizeOf(context).width >= 720;
    return Scaffold(
      appBar: AppBar(title: const Text(appName)),
      body: wide
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: selected < 0 ? null : selected,
                  onDestinationSelected: go,
                  labelType: NavigationRailLabelType.all,
                  destinations: [
                    for (final d in destinations)
                      NavigationRailDestination(
                        icon: Icon(d.icon),
                        label: Text(d.label),
                      ),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: child),
              ],
            )
          : child,
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: selected < 0 ? 0 : selected,
              onDestinationSelected: go,
              destinations: [
                for (final d in destinations)
                  NavigationDestination(icon: Icon(d.icon), label: d.label),
              ],
            ),
    );
  }
}

/// A page's content, centred and no wider than reads well.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720),
      child: ListView(padding: const EdgeInsets.all(16), children: children),
    ),
  );
}
