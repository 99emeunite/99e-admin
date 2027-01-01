import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:admin_scouts/core/shrink.dart';
import 'package:admin_scouts/data/app_state.dart';
import 'package:admin_scouts/data/device_store.dart';
import 'package:admin_scouts/data/drive_picker.dart';
import 'package:admin_scouts/data/file_pick.dart';
import 'package:admin_scouts/data/google_auth.dart';
import 'package:admin_scouts/data/push_device.dart';
import 'package:admin_scouts/data/receipt_device.dart';
import 'package:admin_scouts/data/web_version.dart';
import 'package:admin_scouts/main.dart';
import 'package:admin_scouts/ui/icons.dart';
import 'package:fleather/fleather.dart' show EditorState, RawEditor;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart'
    show
        DeltaTextInputClient,
        TextEditingDelta,
        TextEditingDeltaDeletion,
        TextEditingDeltaInsertion;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

typedef Route = (int, Object) Function(Map<String, dynamic> body);

/// The server as the app sees it: an answer per "METHOD /path" (JSON, or a file's bytes), and every
/// request it received.
class FakeServer {
  FakeServer(this.routes, {this.offline = false});

  final Map<String, Route> routes;

  /// Every request fails as without a connection.
  bool offline;

  /// The server does what it receives, but the connection is lost before its answer comes back.
  var answersLost = false;

  /// While set, what it does is answered once this completes: a slow connection.
  Completer<void>? holding;

  /// [key]: what a write is sent under, for the server to do it once; [token]: the session's.
  final requests =
      <
        ({
          String route,
          Map<String, String> query,
          Map<String, dynamic> body,
          String? key,
          String? token,
        })
      >[];

  late final client = MockClient((req) async {
    final route = '${req.method} ${req.url.path}';
    final body = req.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(req.body) as Map<String, dynamic>;
    requests.add((
      route: route,
      query: req.url.queryParameters,
      body: body,
      key: req.headers['Idempotency-Key'],
      token: req.headers['Authorization']?.replaceFirst('Bearer ', ''),
    ));
    if (offline) throw http.ClientException('offline');
    final handler = routes[route];
    if (handler == null) {
      return http.Response(jsonEncode({'error': 'not_found'}), 404);
    }
    final (status, answer) = handler(body);
    if (holding case final held?) await held.future;
    if (answersLost) throw http.ClientException('answer lost');
    if (answer is Uint8List) return http.Response.bytes(answer, status);
    return http.Response.bytes(
      utf8.encode(jsonEncode(answer)),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  });

  List<Map<String, dynamic>> bodiesOf(String route) => [
    for (final r in requests)
      if (r.route == route) r.body,
  ];
}

Map<String, dynamic> userJson({
  int id = 1,
  String name = 'Akela',
  String email = 'akela@example.be',
  bool isAdmin = true,
  bool unitStaff = false,
  String? branch,
  String? totem,
  String? birthday,
  List<String> campDays = const [],
  List<String> passageDays = const [],
  List<String> arcEnCielDays = const [],
  bool hasPassword = true,
  String? googleEmail,
}) => {
  'id': id,
  'email': email,
  'name': name,
  'isAdmin': isAdmin,
  'unitStaff': unitStaff,
  'branch': branch,
  'totem': totem,
  'birthday': birthday,
  'campDays': campDays,
  'passageDays': passageDays,
  'arcEnCielDays': arcEnCielDays,
  'hasPassword': hasPassword,
  'googleEmail': googleEmail,
};

/// [user] as the administration lists them, linked to the member [personId] when given.
Map<String, dynamic> accountJson(
  Map<String, dynamic> user, {
  int createdAt = 0,
  int? personId,
  String? personName,
  String? totem,
  String? cubTotem,
  List<String> sections = const [],
  bool active = false,
}) => {
  ...user,
  'createdAt': createdAt,
  'personId': personId,
  'personName': personName,
  'totem': totem,
  'cubTotem': cubTotem,
  'sections': sections,
  'active': active,
};

Map<String, dynamic> status({
  bool needsSetup = false,
  bool setupCodeRequired = false,
  bool passwordReset = false,
  String? googleClientId,
  bool googleCode = false,
  String? googleApiKey,
  String? revision,
}) => {
  'needsSetup': needsSetup,
  'setupCodeRequired': setupCodeRequired,
  'passwordReset': passwordReset,
  'googleClientId': googleClientId,
  'googleCode': googleCode,
  'googleApiKey': googleApiKey,
  'app': 'admin-scouts',
  'revision': revision,
};

/// What the page of the admin mode's users reads: no account and no invite, but for what [routes]
/// answer.
Map<String, Route> usersRoutes(Map<String, Route> routes) => {
  'GET /api/admin/users': (_) => (200, {'users': []}),
  'GET /api/admin/invites': (_) => (200, {'invites': []}),
  ...routes,
};

/// What the page of the admin mode's connections reads: a server without Google's sign-in, nothing
/// linked and no e-mail sent, but for what [routes] answer.
Map<String, Route> connectionRoutes(Map<String, Route> routes) => {
  'GET /api/auth/status': (_) => (200, status()),
  'GET /api/admin/calendar': (_) => (200, {'calendar': null}),
  'GET /api/admin/meetings': (_) => (200, {'meetings': null}),
  'GET /api/admin/drive': (_) => (200, {'drive': null}),
  'GET /api/admin/mail': (_) => (200, {'mail': null, 'emails': []}),
  ...routes,
};

/// Google's window, answering with the next of [tokens], and of [accessCodes] when asked for an access.
class FakeGoogleAuth implements GoogleAuth {
  FakeGoogleAuth(
    this.tokens, {
    this.givesServerCode = false,
    this.accessCodes = const [],
    this.driveAccessTokens = const [],
  });

  final List<String?> tokens;
  final List<String?> accessCodes;
  final List<String?> driveAccessTokens;
  var windowsOpened = 0;
  final accessesAsked = <GoogleAccess>[];
  var accessWindowsOpened = 0;

  @override
  Future<void> initialize(String clientId) async {}

  @override
  Future<String?> signIn() async => tokens[windowsOpened++];

  @override
  final bool givesServerCode;

  @override
  Future<String?> accessCode(GoogleAccess access) async {
    accessesAsked.add(access);
    return accessCodes[accessesAsked.length - 1];
  }

  @override
  Future<String?> driveAccessToken() async =>
      driveAccessTokens[accessWindowsOpened++];
}

/// A browser's notifications: [granted] is what the member answers when asked for them.
class FakePushDevice implements PushDevice {
  FakePushDevice({
    this.supported = true,
    this.granted = true,
    this.subscribed,
    this.throughFirebase = false,
  });

  @override
  final bool supported;
  final bool granted;

  /// The Android app, which subscribes by a token.
  @override
  final bool throughFirebase;

  /// What Firebase hands the app.
  final received = StreamController<PushMessage>();

  @override
  Stream<PushMessage> get messages => received.stream;

  Future<void> close() => received.close();

  /// The address of its subscription, null while it has none.
  String? subscribed;

  /// The server's keys it was asked to subscribe under.
  final keys = <String>[];

  PushSubscription? get _subscription => switch (subscribed) {
    final address? when throughFirebase => {'token': address},
    final address? => {
      'endpoint': address,
      'p256dh': 'point',
      'auth': 'secret',
    },
    null => null,
  };

  @override
  Future<PushSubscription?> subscription() async => _subscription;

  @override
  Future<PushSubscription?> subscribe(String key) async {
    keys.add(key);
    if (granted) subscribed = 'https://push.test/${keys.length}';
    return _subscription;
  }

  @override
  Future<void> unsubscribe() async => subscribed = null;
}

/// The device's file picker, answering with the next of [files], and of [receiptPicks] when asked
/// for receipts; [pdfsAsked] tells, for each of these, whether PDFs could be chosen; [saved] is what the
/// app saved.
class FakeFilePick implements FilePick {
  FakeFilePick(
    this.files, {
    this.receiptPicks = const [],
    this.named = const [],
  });

  final List<Uint8List?> files;
  final List<List<Uint8List>> receiptPicks;
  final List<({String name, Uint8List bytes})> named;
  final pdfsAsked = <bool>[];
  final saved = <({String name, Uint8List pdf})>[];
  var opened = 0;

  @override
  Future<void> savePdf(String fileName, Uint8List pdf) async =>
      saved.add((name: fileName, pdf: pdf));

  @override
  Future<Uint8List?> csv() async => files[opened++];

  @override
  Future<Uint8List?> pdf() async => files[opened++];

  @override
  Future<List<({String name, Uint8List bytes})>> pdfs() async => named;

  @override
  Future<Uint8List?> xlsx() async => files[opened++];

  @override
  Future<Uint8List?> image() async => files[opened++];

  @override
  Future<List<Uint8List>> receipts({required bool pdfs}) async {
    pdfsAsked.add(pdfs);
    return receiptPicks[pdfsAsked.length - 1];
  }
}

Future<void> _editRichText(
  WidgetTester tester,
  TextEditingDelta Function(TextEditingValue now) edit,
) async {
  final editor = tester.state<EditorState>(find.byType(RawEditor));
  editor.requestKeyboard();
  await tester.pumpAndSettle();
  (editor as DeltaTextInputClient).updateEditingValueWithDeltas([
    edit(editor.textEditingValue),
  ]);
  await tester.pumpAndSettle();
}

/// Types [text] where the cursor is in the only rich text field, as a keyboard does.
Future<void> typeRichText(WidgetTester tester, String text) => _editRichText(
  tester,
  (now) => TextEditingDeltaInsertion(
    oldText: now.text,
    textInserted: text,
    insertionOffset: now.selection.baseOffset,
    selection: TextSelection.collapsed(
      offset: now.selection.baseOffset + text.length,
    ),
    composing: TextRange.empty,
  ),
);

/// Selects all of the only rich text field, and deletes it.
Future<void> eraseRichText(WidgetTester tester) => _editRichText(
  tester,
  (now) => TextEditingDeltaDeletion(
    oldText: now.text,
    deletedRange: TextRange(start: 0, end: now.text.length - 1),
    selection: const TextSelection.collapsed(offset: 0),
    composing: TextRange.empty,
  ),
);

/// A page longer than the screen, whole, without scrolling. Wide: a test's admin mode has its rail
/// whatever the surface, and the page what the rail leaves.
Future<void> wholePage(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(800, 3200));
  await tester.pumpAndSettle();
}

/// The wheel moves [content] up on a wide screen, the mouse at either side of the page or over it.
Future<void> expectWheelScrollsAnywhere(
  WidgetTester tester,
  Finder content,
) async {
  await tester.binding.setSurfaceSize(const Size(1600, 250));
  await tester.pumpAndSettle();
  final mouse = TestPointer(1, PointerDeviceKind.mouse);
  for (final x in [20.0, 800.0, 1580.0]) {
    final before = tester.getTopLeft(content).dy;
    await tester.sendEventToBinding(mouse.hover(Offset(x, 200)));
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, 10)));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(content).dy, before - 10, reason: 'at $x');
  }
}

Finder findIcon(AppIcons icon) =>
    find.byWidgetPredicate((w) => w is AppIcon && w.icon == icon);

/// The app on [location], signed in as [user] when given, by the administrator [openedBy] if not by
/// themselves.
Future<AppState> pumpApp(
  WidgetTester tester,
  FakeServer server, {
  Map<String, dynamic>? user,
  Map<String, dynamic>? openedBy,
  GoogleAuth? google,
  FilePick? files,
  ReadText? readText,
  PdfPages? pdfPages,
  PickDriveFolder? pickDriveFolder,
  TakePhotos? takePhotos,
  PushDevice? push,
  WebVersion? webVersion,
  DeviceStore? store,
  DateTime Function()? now,
  String location = '/',
}) async {
  SharedPreferences.setMockInitialValues({
    if (user != null) ...{'token': 'session-token', 'user': jsonEncode(user)},
    if (openedBy != null)
      'own-session': jsonEncode({'token': 'own-token', 'user': openedBy}),
  });
  final state = AppState(
    serverUrl: 'http://server.test',
    googleAuth: google,
    filePick: files ?? FakeFilePick([]),
    shrink: (photo, {side = maxPhotoSide, color = false}) async =>
        shrinkPhoto(photo, side: side, color: color),
    readText: readText,
    pdfPages: pdfPages,
    pickDriveFolder: pickDriveFolder,
    takePhotos: takePhotos,
    push: push,
    webVersion: webVersion,
    now: now ?? () => DateTime(2026, 10, 1, 10),
    store: store ?? MemoryStore(),
    httpClient: server.client,
  );
  await tester.runAsync(state.init);
  await tester.binding.setSurfaceSize(const Size(400, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(AdminApp(state: state, initialLocation: location));
  await tester.pumpAndSettle();
  return state;
}

/// The device, keeping what it is asked to open.
class FakeUrlLauncher extends UrlLauncherPlatform {
  final opened = <(String, PreferredLaunchMode)>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    opened.add((url, options.mode));
    return true;
  }
}

/// Stands for the device's launcher until the test ends.
FakeUrlLauncher fakeUrlLauncher() {
  final launcher = FakeUrlLauncher();
  final before = UrlLauncherPlatform.instance;
  UrlLauncherPlatform.instance = launcher;
  addTearDown(() => UrlLauncherPlatform.instance = before);
  return launcher;
}
