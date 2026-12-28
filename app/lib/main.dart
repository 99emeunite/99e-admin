import 'dart:async';

import 'package:fleather/fleather.dart' show FleatherLocalizations;
import 'package:flutter/foundation.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'core/app_info.dart';
import 'data/app_state.dart';
import 'data/drive_picker.dart';
import 'data/file_pick.dart';
import 'data/google_auth.dart';
import 'data/push_device.dart';
import 'data/receipt_device.dart';
import 'data/web_version.dart';
import 'ui/impersonation.dart';
import 'ui/new_version.dart';
import 'ui/offline.dart';
import 'ui/router.dart';
import 'ui/scope.dart';
import 'ui/sign_out.dart';
import 'ui/theme.dart';

/// The server's address. On the web the app is served by the server itself, so it defaults to the
/// page's origin. A mobile build sets it: --dart-define=SERVER_URL=https://99eme-admin.fly.dev
const _serverUrl = String.fromEnvironment('SERVER_URL');

Future<void> main() async {
  // Addresses without '#' (/admin/users): the server answers every page with the app.
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState(
    serverUrl: _serverUrl.isNotEmpty
        ? _serverUrl
        : (kIsWeb ? Uri.base.origin : ''),
    // Google sign-in is set up for the web and Android only: iOS needs a client of its own, named
    // in Info.plist (see the README).
    googleAuth: kIsWeb || defaultTargetPlatform == TargetPlatform.android
        ? PluginGoogleAuth()
        : null,
    filePick: PluginFilePick(),
    takePhotos: deviceTakePhotos,
    push: devicePush,
    webVersion: deviceWebVersion,
    readText: deviceReadText,
    pdfPages: devicePdfPages,
    pickDriveFolder: devicePickDriveFolder,
  );
  await state.init();
  runApp(AdminApp(state: state));
}

class AdminApp extends StatefulWidget {
  const AdminApp({super.key, required this.state, this.initialLocation});

  final AppState state;

  /// The page to open on, for tests; the app opens on its address.
  final String? initialLocation;

  @override
  State<AdminApp> createState() => _AdminAppState();
}

class _AdminAppState extends State<AdminApp> {
  late final GoRouter _router = buildRouter(
    widget.state,
    initialLocation: widget.initialLocation,
  );

  final _messenger = GlobalKey<ScaffoldMessengerState>();
  late final StreamSubscription<PushMessage>? _notifications = widget
      .state
      .push
      ?.messages
      .listen(_notified);

  @override
  void initState() {
    super.initState();
    _notifications;
  }

  @override
  void dispose() {
    _notifications?.cancel();
    _router.dispose();
    super.dispose();
  }

  /// A notification touched opens its page; one that comes with the app in front is said here.
  void _notified(PushMessage message) {
    if (message.opened) return _router.go(message.url);
    unawaited(widget.state.countNotifications());
    _messenger.currentState?.showSnackBar(
      SnackBar(
        content: Text('${message.title}\n${message.body}'),
        action: SnackBarAction(
          label: 'Voir',
          onPressed: () => _router.go(message.url),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AppScope(
    state: widget.state,
    child: ValueListenableBuilder(
      valueListenable: widget.state.brightness,
      builder: (_, brightness, _) => MaterialApp.router(
        title: appName,
        scaffoldMessengerKey: _messenger,
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: switch (brightness) {
          Brightness.light => ThemeMode.light,
          Brightness.dark => ThemeMode.dark,
          null => ThemeMode.system,
        },
        locale: const Locale('fr'),
        // Flutter's own texts (« Fermer », « Coller », the calendar) in French.
        localizationsDelegates: const [
          ...GlobalMaterialLocalizations.delegates,
          FleatherLocalizations.delegate,
        ],
        supportedLocales: const [Locale('fr')],
        routerConfig: _router,
        builder: (_, child) => OfflineBanner(
          onWaiting: () {
            if (_router.state.matchedLocation != waitingPath) {
              _router.push(waitingPath);
            }
          },
          child: NewVersionBanner(
            child: ImpersonationBanner(
              onLeave: () =>
                  signOut(_router.routerDelegate.navigatorKey.currentContext!),
              child: child!,
            ),
          ),
        ),
      ),
    ),
  );
}
