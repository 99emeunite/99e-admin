import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../data/app_state.dart';
import 'account_screen.dart';
import 'admin/drive_screen.dart';
import 'admin/invites_screen.dart';
import 'admin/users_screen.dart';
import 'admin/years_screen.dart';
import 'home_screen.dart';
import 'members/delegates_screen.dart';
import 'members/section_screen.dart';
import 'members/sections_screen.dart';
import 'modules.dart';
import 'shell.dart';
import 'sign_in_screen.dart';

const signInPath = '/sign-in';

/// Every page has an address, so that a reload or a link opens the same page. Signed out, the app
/// asks to sign in, then opens the page asked for.
GoRouter buildRouter(AppState state, {String? initialLocation}) {
  final memory = ModeMemory();
  final root = GlobalKey<NavigatorState>();
  List<GoRoute> overModule(Map<String, ModulePage> pages) => [
    for (final MapEntry(key: path, value: page) in pages.entries)
      GoRoute(
        path: path,
        parentNavigatorKey: root,
        builder: (_, route) => page.build(route),
        routes: overModule(page.pages),
      ),
  ];
  return GoRouter(
    navigatorKey: root,
    initialLocation: initialLocation ?? '/',
    refreshListenable: state,
    redirect: (context, route) {
      final atSignIn = route.matchedLocation == signInPath;
      if (!state.signedIn) {
        if (atSignIn) return null;
        final asked = route.uri.toString();
        return asked == '/'
            ? signInPath
            : Uri(
                path: signInPath,
                queryParameters: {'from': asked},
              ).toString();
      }
      if (atSignIn) {
        final from = route.uri.queryParameters['from'];
        return from != null && from.startsWith('/') && !from.startsWith('//')
            ? from
            : '/';
      }
      if (route.matchedLocation.startsWith('/admin') && !state.user!.isAdmin) {
        return '/';
      }
      return null;
    },
    routes: [
      GoRoute(path: signInPath, builder: (_, _) => const SignInScreen()),
      ShellRoute(
        builder: (_, route, child) => Shell(
          location: route.matchedLocation,
          memory: memory,
          child: child,
        ),
        routes: [
          GoRoute(path: '/', builder: (_, _) => const HomeScreen()),
          GoRoute(path: '/account', builder: (_, _) => const AccountScreen()),
          for (final m in modules)
            GoRoute(
              path: m.path,
              builder: (_, _) => m.page,
              routes: overModule(m.pages),
            ),
        ],
      ),
      ShellRoute(
        builder: (_, route, child) => AdminShell(
          location: route.matchedLocation,
          memory: memory,
          child: child,
        ),
        routes: [
          GoRoute(path: '/admin/users', builder: (_, _) => const UsersScreen()),
          GoRoute(
            path: '/admin/invites',
            builder: (_, _) => const InvitesScreen(),
          ),
          GoRoute(path: '/admin/years', builder: (_, _) => const YearsScreen()),
          GoRoute(path: '/admin/drive', builder: (_, _) => const DriveScreen()),
          GoRoute(
            path: '/admin/sections',
            builder: (_, _) => const SectionsScreen(),
            routes: [
              // Over the admin mode's tabs, with a back button. Before ':id', which it would match.
              GoRoute(
                path: 'delegates',
                parentNavigatorKey: root,
                builder: (_, _) => const DelegatesScreen(),
              ),
              GoRoute(
                path: ':id',
                parentNavigatorKey: root,
                builder: (_, route) => SectionScreen(
                  sectionId: int.parse(route.pathParameters['id']!),
                ),
              ),
            ],
          ),
        ],
      ),
    ],
  );
}
