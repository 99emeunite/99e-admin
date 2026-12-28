import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../data/app_state.dart';
import 'account_screen.dart';
import 'admin/drive_screen.dart';
import 'admin/invites_screen.dart';
import 'admin/mail_screen.dart';
import 'admin/rooms_screen.dart';
import 'admin/user_screen.dart';
import 'admin/users_screen.dart';
import 'admin/years_screen.dart';
import 'debts_screen.dart';
import 'home_screen.dart';
import 'modules.dart';
import 'notifications_screen.dart';
import 'shell.dart';
import 'reset_password_screens.dart';
import 'sign_in_screen.dart';
import 'waiting_screen.dart';

const signInPath = '/sign-in';
const forgotPasswordPath = '/forgot-password';

/// From the link of the e-mail (server/app.js).
const resetPasswordPath = '/reset-password';
const waitingPath = '/waiting';

/// Every page has an address, so that a reload or a link opens the same page. Signed out, the app
/// asks to sign in, then opens the page asked for.
GoRouter buildRouter(AppState state, {String? initialLocation}) {
  // go_router leaves the address bar on the page beneath a pushed one unless told otherwise.
  GoRouter.optionURLReflectsImperativeAPIs = true;
  final memory = ModeMemory();
  final root = GlobalKey<NavigatorState>();
  List<GoRoute> overModule(Map<String, ModulePage> pages) => [
    for (final MapEntry(key: path, value: page) in pages.entries)
      GoRoute(
        path: path,
        parentNavigatorKey: root,
        // The browser's back button may go from one section straight to another: without a key, the
        // second would show the first one's content.
        builder: (_, route) => KeyedSubtree(
          key: ValueKey(route.matchedLocation),
          child: page.build(route),
        ),
        routes: overModule(page.pages),
      ),
  ];
  return GoRouter(
    navigatorKey: root,
    initialLocation: initialLocation ?? '/',
    refreshListenable: state,
    redirect: (context, route) {
      // Signed in or not: a member may have lost the password of an account still open here.
      if (route.matchedLocation == forgotPasswordPath ||
          route.matchedLocation == resetPasswordPath) {
        return null;
      }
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
      GoRoute(
        path: signInPath,
        builder: (_, route) =>
            SignInScreen(inviteCode: route.uri.queryParameters['invite']),
      ),
      GoRoute(
        path: forgotPasswordPath,
        builder: (_, route) =>
            ForgotPasswordScreen(email: route.extra as String?),
      ),
      GoRoute(
        path: resetPasswordPath,
        builder: (_, route) => ResetPasswordScreen(
          token: route.uri.queryParameters['token'] ?? '',
        ),
      ),
      ShellRoute(
        builder: (_, route, child) => Shell(
          location: route.matchedLocation,
          memory: memory,
          child: child,
        ),
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const HomeScreen(),
            routes: [
              // Under the home page, for a reload to leave a way back.
              GoRoute(
                path: waitingPath,
                parentNavigatorKey: root,
                builder: (_, _) => const WaitingScreen(),
              ),
            ],
          ),
          GoRoute(
            path: '/account',
            builder: (_, _) => const AccountScreen(),
            routes: overModule({
              'debts': ModulePage((_) => const DebtsScreen()),
            }),
          ),
          GoRoute(
            path: notificationsPath,
            builder: (_, _) => const NotificationsScreen(),
          ),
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
          GoRoute(
            path: '/admin/users',
            builder: (_, _) => const UsersScreen(),
            routes: overModule({
              ':id': ModulePage(
                (route) =>
                    UserScreen(userId: int.parse(route.pathParameters['id']!)),
              ),
            }),
          ),
          GoRoute(
            path: '/admin/invites',
            builder: (_, _) => const InvitesScreen(),
          ),
          GoRoute(path: '/admin/years', builder: (_, _) => const YearsScreen()),
          GoRoute(
            path: '/admin/rooms',
            builder: (_, _) => const AdminRoomsScreen(),
          ),
          GoRoute(path: '/admin/drive', builder: (_, _) => const DriveScreen()),
          GoRoute(path: '/admin/mail', builder: (_, _) => const MailScreen()),
        ],
      ),
    ],
  );
}
