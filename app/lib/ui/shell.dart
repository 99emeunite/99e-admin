import 'dart:math';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/app_info.dart';
import '../core/models.dart';
import 'branch_logo.dart';
import 'home_dress.dart';
import 'icons.dart';
import 'modules.dart';
import 'notifications_screen.dart';
import 'scope.dart';

typedef _Destination = ({String path, AppIcons icon, String label});

/// Where each mode was left, so that the admin mode button comes back to it.
class ModeMemory {
  String? usual;
  String? admin;
}

/// The usual frame: the modules, from the home page, the notifications and the member's account.
/// On the home page, it is dressed for the feast of the day as the page is.
class Shell extends StatefulWidget {
  const Shell({
    super.key,
    required this.location,
    required this.memory,
    required this.child,
  });

  final String location;
  final ModeMemory memory;
  final Widget child;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Left open on a feast's eve, the app may come back to the front on the day.
    _lifecycle = AppLifecycleListener(onResume: () => setState(() {}));
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Shell(:location, :memory, :child) = widget;
    memory.usual = location;
    final dress = location == '/' ? HomeDress.today(context.app) : null;
    final module = modules
        .where((m) => location == m.path || location.startsWith('${m.path}/'))
        .firstOrNull;
    // A page of the bar takes the place of the home page: with none beneath it, Android's back
    // gesture would close the app.
    return PopScope(
      canPop: location == '/',
      onPopInvokedWithResult: (popped, _) {
        if (!popped) context.go('/');
      },
      child: _Dressed(
        dress: dress,
        child: Scaffold(
          appBar: PageBar(
            leading: location == '/'
                ? const Center(child: UnitLogo(size: 36))
                : Center(
                    child: BarButton(
                      tooltip: 'Modules',
                      icon: 'modules',
                      onPressed: () => context.go('/'),
                    ),
                  ),
            title: Text(
              module?.name ??
                  switch (location) {
                    '/account' => 'Mon compte',
                    notificationsPath => 'Notifications',
                    _ => appName,
                  },
            ),
            actions: [
              _HelpButton(module?.path.substring(1) ?? 'index'),
              if (context.app.user?.isAdmin ?? false)
                _AdminModeButton(memory: memory),
              NotificationsButton(location: location),
              BarButton(
                tooltip: 'Mon compte',
                icon: switch (context.app.user?.branch) {
                  null => 'account',
                  Branch.route || Branch.iama => 'account_route',
                  final branch => 'account_${branch.name}',
                },
                isSelected: location == '/account',
                onPressed: () => context.go('/account'),
              ),
            ],
          ),
          body: child,
        ),
      ),
    );
  }
}

/// [child] in the colours of [dress], on the page that wears it.
class _Dressed extends StatelessWidget {
  const _Dressed({required this.dress, required this.child});

  final HomeDress? dress;
  final Widget child;

  @override
  Widget build(BuildContext context) => switch (dress) {
    null => child,
    final dress => Theme(data: dress.theme, child: child),
  };
}

/// The admin mode: the accounts with their invites, and what the server is connected to, under a bar of its own
/// colour, at the bottom on a phone, at the side on a wider screen.
class AdminShell extends StatelessWidget {
  const AdminShell({
    super.key,
    required this.location,
    required this.memory,
    required this.child,
  });

  final String location;
  final ModeMemory memory;
  final Widget child;

  /// Wider than its longest label, which would otherwise set its width.
  static const _railWidth = 88.0;
  static const _railLine = 1.0;

  static const List<_Destination> _destinations = [
    (path: '/admin/users', icon: AppIcons.users, label: 'Utilisateurs'),
    (path: '/admin/connections', icon: AppIcons.link, label: 'Connexions'),
  ];

  @override
  Widget build(BuildContext context) {
    memory.admin = location;
    final scheme = Theme.of(context).colorScheme;
    final selected = _destinations.indexWhere(
      (d) => location == d.path || location.startsWith('${d.path}/'),
    );
    void go(int i) => context.go(_destinations[i].path);
    final wide = MediaQuery.sizeOf(context).width >= 720;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) context.go(memory.usual ?? '/');
      },
      child: Scaffold(
        appBar: PageBar(
          backgroundColor: scheme.primaryContainer,
          foregroundColor: scheme.onPrimaryContainer,
          beside: wide ? _railWidth + _railLine : 0,
          title: const Text('Administration'),
          actions: [
            const _HelpButton('admin'),
            NotificationsButton(location: location),
            _AdminModeButton(memory: memory, on: true),
          ],
        ),
        body: wide
            ? Row(
                children: [
                  NavigationRail(
                    minWidth: _railWidth,
                    selectedIndex: selected < 0 ? null : selected,
                    onDestinationSelected: go,
                    labelType: NavigationRailLabelType.all,
                    destinations: [
                      for (final d in _destinations)
                        NavigationRailDestination(
                          icon: AppIcon(d.icon),
                          label: Text(d.label),
                        ),
                    ],
                  ),
                  const VerticalDivider(width: _railLine),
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
                  for (final d in _destinations)
                    NavigationDestination(
                      icon: AppIcon(d.icon),
                      label: d.label,
                    ),
                ],
              ),
      ),
    );
  }
}

/// The administrator's way in and out of the admin mode: the mode follows the address
/// (/admin/...).
class _AdminModeButton extends StatelessWidget {
  const _AdminModeButton({required this.memory, this.on = false});

  final ModeMemory memory;
  final bool on;

  @override
  Widget build(BuildContext context) => BarButton(
    tooltip: on ? 'Quitter le mode admin' : 'Passer en mode admin',
    icon: Theme.of(context).brightness == Brightness.dark
        ? 'admin_dark'
        : 'admin',
    isSelected: on,
    onPressed: () =>
        context.go(on ? memory.usual ?? '/' : memory.admin ?? '/admin/users'),
  );
}

/// The members' help (app/web/aide) is pages of the server, not of the app: [page] opens in the
/// browser.
class _HelpButton extends StatelessWidget {
  const _HelpButton(this.page);

  final String page;

  @override
  Widget build(BuildContext context) => BarButton(
    tooltip: 'Aide',
    icon: 'help',
    onPressed: () => launchUrl(
      Uri.parse(context.readApp.serverUrl).resolve('/aide/$page.html'),
      mode: LaunchMode.externalApplication,
    ),
  );
}

/// A button of the bar, by the name of its coloured icon in assets/bar: a ring says that it is on,
/// a badge counts what is [unread], another, at the bottom, what is still [toDo].
class BarButton extends StatelessWidget {
  const BarButton({
    super.key,
    required this.tooltip,
    required this.icon,
    this.isSelected,
    this.unread = 0,
    this.toDo = 0,
    required this.onPressed,
  });

  final String tooltip;
  final String icon;
  final bool? isSelected;
  final int unread;
  final int toDo;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ring = BorderSide(width: 2, color: IconTheme.of(context).color!);
    return IconButton(
      tooltip: tooltip,
      isSelected: isSelected,
      style: ButtonStyle(
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        fixedSize: const WidgetStatePropertyAll(Size.square(42)),
        side: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? ring : null,
        ),
      ),
      icon: Badge.count(
        count: toDo,
        isLabelVisible: toDo > 0,
        alignment: AlignmentDirectional.bottomEnd,
        // Clear of the bar's line, as the other is of its top.
        offset: const Offset(4, -12),
        backgroundColor: scheme.secondary,
        textColor: scheme.onSecondary,
        child: Badge.count(
          count: unread,
          isLabelVisible: unread > 0,
          child: SvgPicture.asset(
            'assets/bar/$icon.svg',
            width: 34,
            height: 34,
            excludeFromSemantics: true,
          ),
        ),
      ),
      onPressed: onPressed,
    );
  }
}

/// As wide as reads well.
const _pageWidth = BoxConstraints(maxWidth: 720);

/// What a page [width] wide leaves at each side of what it holds.
double pageMargin(double width) => 16 + max(0, width - _pageWidth.maxWidth) / 2;

/// A page's bar: its ground and its line cross the whole window, what it holds stands over the
/// [PageBody].
class PageBar extends StatelessWidget implements PreferredSizeWidget {
  const PageBar({
    super.key,
    this.leading,
    required this.title,
    this.actions,
    this.bottom,
    this.backgroundColor,
    this.foregroundColor,
    this.beside = 0,
  });

  final Widget? leading;
  final Widget title;
  final List<Widget>? actions;
  final PreferredSizeWidget? bottom;
  final Color? backgroundColor;
  final Color? foregroundColor;

  /// The width of what stands at the left of the [PageBody], under the bar.
  final double beside;

  @override
  Size get preferredSize =>
      Size.fromHeight(kToolbarHeight + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    final theme = AppBarTheme.of(context);
    return Material(
      color: backgroundColor ?? theme.backgroundColor,
      shape: theme.shape,
      child: Padding(
        padding: EdgeInsets.only(left: beside),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: _pageWidth,
            child: AppBar(
              leading: leading,
              title: title,
              actions: actions,
              bottom: bottom,
              backgroundColor: backgroundColor,
              foregroundColor: foregroundColor,
              shape: const Border(),
            ),
          ),
        ),
      ),
    );
  }
}

/// What a page holds under its bar, centred and no wider than reads well.
class PageWidth extends StatelessWidget {
  const PageWidth({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(constraints: _pageWidth, child: child),
  );
}

/// A page's content, as a list the whole window scrolls: its margins are the list's own padding.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, box) => ListView(
      padding: EdgeInsets.symmetric(
        vertical: 16,
        horizontal: pageMargin(box.maxWidth),
      ),
      children: children,
    ),
  );
}
