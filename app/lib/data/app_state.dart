import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/attestations_pdf.dart';
import '../core/bank_statement.dart';
import '../core/epc.dart';
import '../core/feasts.dart';
import '../core/models.dart';
import '../core/receipt_reading.dart';
import '../core/shrink.dart';
import 'receipt_device.dart';
import 'api.dart';
import 'device_store.dart';
import 'drive_picker.dart';
import 'file_pick.dart';
import 'google_auth.dart';
import 'outbox.dart';
import 'push_device.dart';
import 'web_version.dart';

/// [emailTo] is null when no e-mail was to leave: a server that sends none, or no address known.
/// [emailError] is why the one to [emailTo] did not.
typedef NewInvite = ({
  String code,
  DateTime expiresAt,
  String? emailTo,
  ApiException? emailError,
});

typedef AuthStatus = ({
  bool needsSetup,
  bool setupCodeRequired,
  bool passwordReset,
  String? googleClientId,
  String? googleApiKey,
});

class AppState extends ChangeNotifier {
  AppState({
    required this.serverUrl,
    this.googleAuth,
    required this.filePick,
    this.shrink = _shrinkAside,
    this.readText,
    this.pdfPages,
    this.pickDriveFolder,
    this.takePhotos,
    this.push,
    this.webVersion,
    this.now = DateTime.now,
    DeviceStore? store,
    http.Client? httpClient,
  }) : api = Api(baseUrl: serverUrl, client: httpClient),
       _givenStore = store;

  static Future<Uint8List?> _shrinkAside(
    Uint8List photo, {
    int side = maxPhotoSide,
    bool color = false,
  }) => compute(_shrinkTo, (photo: photo, side: side, color: color));

  static Uint8List? _shrinkTo(({Uint8List photo, int side, bool color}) to) =>
      shrinkPhoto(to.photo, side: to.side, color: to.color);

  final String serverUrl;

  /// Null where Google sign-in is not configured (iOS, for now).
  final GoogleAuth? googleAuth;
  final FilePick filePick;

  /// A photo as it is stored ([shrinkPhoto]), null if it is not an image. Away from the screen's
  /// thread, where there is another; a test shrinks in place.
  final Future<Uint8List?> Function(Uint8List photo, {int side, bool color})
  shrink;

  /// Null where the device cannot read a receipt's photo.
  final ReadText? readText;

  /// Null where the device cannot draw a PDF receipt.
  final PdfPages? pdfPages;

  /// Null where Google's folder picker cannot open.
  final PickDriveFolder? pickDriveFolder;

  /// The device's scanner of documents, or the browser's camera; null where photos are chosen
  /// among its files.
  final TakePhotos? takePhotos;

  /// Null where no push service reaches the app.
  final PushDevice? push;

  /// Null where the app is not the server's to update.
  final WebVersion? webVersion;

  /// The device's clock, but in a test.
  final DateTime Function() now;
  final Api api;
  late final SharedPreferences _prefs;

  /// A test's; the device's own otherwise.
  final DeviceStore? _givenStore;
  late final DeviceStore _store;

  User? user;
  bool get signedIn => user != null;

  /// Whether an administrator is signed in as [user], their own session kept for them to come back to.
  bool get impersonating => _ownSession != null;

  /// As the server answers a sign-in: `token` and `user`.
  Map<String, dynamic>? _ownSession;

  /// The server did not answer the last call: the pages are read as the device kept them.
  bool get offline => _offline;
  var _offline = false;

  /// The server has another version of the web app than the one that runs.
  bool get outdated => _outdated;
  var _outdated = false;

  /// When the server gave the oldest of the pages read from the device since it stopped answering.
  DateTime? get keptSince => _keptSince;
  DateTime? _keptSince;

  /// Tells when the server answers again, for the pages shown to be read anew.
  Listenable get back => _back;
  final _back = ValueNotifier(0);

  /// What the member entered that the server has not received yet, the oldest first.
  List<Waiting> get waiting => List.unmodifiable(_waiting);
  var _waiting = <Waiting>[];

  /// Whether what waits is being sent.
  bool get sending => _sending;
  var _sending = false;

  /// The server's ids of what was entered while waiting, by the rank it was kept under.
  var _made = <int, int>{};
  var _next = 1;
  final _random = Random.secure();

  /// The appearance the member chose for this device, whoever signs in on it; null follows the
  /// device's own.
  ValueListenable<Brightness?> get brightness => _brightness;
  final _brightness = ValueNotifier<Brightness?>(null);

  /// Read by web/theme.js too, for the page shown while the app loads.
  static const _brightnessKey = 'brightness';
  static const _triedThemeKey = 'triedFeast';
  static const _sceneryKey = 'scenery';
  static const _tokenKey = 'token';
  static const _userKey = 'user';
  static const _ownSessionKey = 'own-session';
  static const _pageKey = 'page:';
  static const _imageKey = 'image:';

  /// By account: what waits stays on the device when its session ends, for the day it signs in again.
  static const _waitingKey = 'waiting:';
  static const _fileKey = 'file:';

  /// A page the device has kept is waited for this long, then read from the device; so is the
  /// answer to what the member enters, which the device then keeps to send later.
  static const _keptPageTimeout = Duration(seconds: 6);

  @override
  void dispose() {
    _back.dispose();
    _brightness.dispose();
    super.dispose();
  }

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    _store = _givenStore ?? await openDeviceStore();
    _brightness.value = Brightness.values
        .asNameMap()[_prefs.getString(_brightnessKey)];
    final token = _prefs.getString(_tokenKey);
    final saved = _prefs.getString(_userKey);
    if (token == null || saved == null) return;
    api.token = token;
    user = User.fromJson(jsonDecode(saved) as Map<String, dynamic>);
    if (_prefs.getString(_ownSessionKey) case final own?) {
      _ownSession = jsonDecode(own) as Map<String, dynamic>;
    }
    await _loadWaiting();
    try {
      await refreshUser();
      unawaited(_sendWaiting());
      unawaited(_keepNotified());
    } on ApiException {
      // Offline, the account last seen stays; a session the server no longer knows has ended.
    }
  }

  /// What the home page is dressed in today: the theme an administrator tries, else the day's own,
  /// else the scenery drawn for the day.
  DayTheme get dayTheme =>
      triedTheme ??
      feastOn(
        now(),
        birthday: user?.birthday,
        campDays: user?.campDays ?? const [],
        passageDays: user?.passageDays ?? const [],
        arcEnCielDays: user?.arcEnCielDays ?? const [],
      ) ??
      DayScenery(scenery, seasonOn(now()));

  /// What the home page shows on a day without a feast, the same until the day ends: drawn among
  /// the sceneries this device has not shown since it last showed them all.
  Scenery get scenery {
    final today = isoDate(now());
    final [day, ...names] = (_prefs.getString(_sceneryKey) ?? '').split(' ');
    final kept = [
      ...names.map((name) => Scenery.values.asNameMap()[name]).nonNulls,
    ];
    if (day == today && kept.isNotEmpty) return kept.first;
    final left = kept.length > 1 ? kept.sublist(1) : [...Scenery.values];
    // A new round never opens on the scenery the last one closed on.
    final open = [...left.where((scenery) => scenery != kept.firstOrNull)];
    final drawn = open[_random.nextInt(open.length)];
    left.remove(drawn);
    unawaited(
      _prefs.setString(
        _sceneryKey,
        [today, drawn.name, ...left.map((scenery) => scenery.name)].join(' '),
      ),
    );
    return drawn;
  }

  /// The theme an administrator chose to see the home page in, on this device until the day ends.
  DayTheme? get triedTheme {
    if (!(user?.isAdmin ?? false)) return null;
    return switch (_prefs.getString(_triedThemeKey)?.split(' ')) {
      [final day, final feast] when day == isoDate(now()) =>
        Feast.values.asNameMap()[feast],
      [final day, final scenery, final season] when day == isoDate(now()) =>
        DayScenery(
          Scenery.values.byName(scenery),
          Season.values.byName(season),
        ),
      _ => null,
    };
  }

  /// [theme] null: the day's own again.
  Future<void> tryTheme(DayTheme? theme) async {
    final name = switch (theme) {
      null => null,
      Feast(:final name) => name,
      DayScenery(:final scenery, :final season) =>
        '${scenery.name} ${season.name}',
    };
    name == null
        ? await _prefs.remove(_triedThemeKey)
        : await _prefs.setString(_triedThemeKey, '${isoDate(now())} $name');
    notifyListeners();
  }

  Future<void> setBrightness(Brightness? brightness) async {
    _brightness.value = brightness;
    brightness == null
        ? await _prefs.remove(_brightnessKey)
        : await _prefs.setString(_brightnessKey, brightness.name);
  }

  /// [AuthStatus.googleClientId] is null when the server does not offer Google sign-in, or, where
  /// Google gives a code ([GoogleAuth.givesServerCode]), cannot exchange one: the button stays hidden.
  Future<AuthStatus> authStatus() async {
    final data = (await api.get('/api/auth/status')) as Map;
    final clientId =
        googleAuth == null ||
            (googleAuth!.givesServerCode && data['googleCode'] != true)
        ? null
        : data['googleClientId'];
    return (
      needsSetup: data['needsSetup'] == true,
      setupCodeRequired: data['setupCodeRequired'] == true,
      passwordReset: data['passwordReset'] == true,
      googleClientId: clientId is String && clientId.isNotEmpty
          ? clientId
          : null,
      googleApiKey: data['googleApiKey'] as String?,
    );
  }

  Future<void> checkVersion() async {
    if (webVersion == null || _outdated) return;
    try {
      final latest = (await api.get('/api/auth/status') as Map)['revision'];
      if (latest == null || latest == webVersion!.revision) return;
      _outdated = true;
      notifyListeners();
    } on ApiException {
      // Without a connection: asked again once the server answers.
    }
  }

  Future<void> login(String email, String password) async => _startSession(
    await api.post('/api/auth/login', {'email': email, 'password': password}),
  );

  /// The server answers the same whether [email] has an account or not.
  Future<void> requestPasswordReset(String email) =>
      api.post('/api/auth/password-reset', {'email': email});

  /// [token] is that of the link the member received. They are signed in with [password], in place of
  /// whoever was on this device.
  Future<void> choosePassword(String token, String password) async {
    final data = await api.post('/api/auth/password-reset/confirm', {
      'token': token,
      'password': password,
    });
    // Twice for an administrator signed in as a member: from that account, then from their own.
    while (signedIn) {
      await logout();
    }
    await _startSession(data);
  }

  Future<void> register({
    required String email,
    required String password,
    required String name,
    String? inviteCode,
    String? setupCode,
  }) async => _startSession(
    await api.post('/api/auth/register', {
      'email': email,
      'password': password,
      'name': name,
      'inviteCode': ?inviteCode,
      'setupCode': ?setupCode,
    }),
  );

  /// The ID token of the account picked in Google's window, null if cancelled.
  Future<String?> googleIdToken(String clientId) async {
    final google = googleAuth!;
    await google.initialize(clientId);
    final got = await google.signIn();
    if (got == null || !google.givesServerCode) return got;
    final data = await api.post('/api/auth/google/code', {'code': got});
    return (data as Map)['idToken'] as String;
  }

  /// Signs in (or, with an invite or setup code, signs up) with a Google ID token.
  Future<void> loginWithGoogle(
    String idToken, {
    String? inviteCode,
    String? setupCode,
  }) async => _startSession(
    await api.post('/api/auth/google', {
      'idToken': idToken,
      'inviteCode': ?inviteCode,
      'setupCode': ?setupCode,
    }),
  );

  Future<void> linkGoogle(String idToken) async => _setUser(
    (await _call(() => api.post('/api/me/google', {'idToken': idToken})))
        as Map,
  );

  /// The server refuses when Google is the only way to sign in.
  Future<void> unlinkGoogle() async =>
      _setUser((await _call(() => api.delete('/api/me/google'))) as Map);

  /// [current] is ignored for an account that has no password yet.
  Future<void> changePassword({String? current, required String next}) async {
    await _call(
      () => api.post('/api/me/password', {'current': ?current, 'next': next}),
    );
    await refreshUser();
  }

  Future<void> refreshUser() async =>
      _setUser((await _call(() => api.get('/api/me'))) as Map);

  /// Opens the account [userId] in place of the administrator's own, until [logout].
  Future<void> impersonate(int userId) => _openAccount('users/$userId');

  /// As [impersonate], for the member [personId] who signs in to no account yet: the server makes
  /// them one if they have none.
  Future<void> impersonatePerson(int personId) =>
      _openAccount('people/$personId');

  Future<void> _openAccount(String of) async {
    final data = await _call(() => api.post('/api/admin/$of/impersonate'));
    final own = {'token': api.token, 'user': user!.toJson()};
    await _prefs.setString(_ownSessionKey, jsonEncode(own));
    _ownSession = own;
    await _startSession(data);
  }

  /// An administrator signed in as a member comes back to their own account.
  Future<void> logout() async {
    final token = api.token;
    try {
      // The next member of this device is not shown this one's notifications.
      if (!impersonating && (push?.supported ?? false)) {
        await setNotified(false);
      }
      await api.post('/api/auth/logout');
    } catch (_) {
      // Offline: the session stays unused on the server until it expires.
    }
    await _endSession(token);
  }

  Future<Accounts> accounts() async {
    final data = await _read('/api/admin/users') as Map;
    final imported = data['deskImportedAt'] as int?;
    return (
      members: [
        for (final u in data['users'] as List)
          Member.fromJson(u as Map<String, dynamic>),
      ],
      deskImportedAt: imported == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(imported),
    );
  }

  Future<List<PersonSummary>> people() => _people('/api/admin/people');

  /// The members of the scout year [yearId], for a treasurer to choose a counterparty among.
  Future<List<PersonSummary>> unitMembers(int yearId) =>
      _people('/api/compta/people?yearId=$yearId');

  Future<List<PersonSummary>> _people(String path) async {
    final data = await _read(path) as Map;
    return [
      for (final p in data['people'] as List)
        PersonSummary.fromJson(p as Map<String, dynamic>),
    ];
  }

  Future<void> setAdmin(int userId, bool isAdmin) =>
      _call(() => api.patch('/api/admin/users/$userId', {'isAdmin': isAdmin}));

  /// A temporary password, to give the member; their sessions end.
  Future<String> resetPassword(int userId) async {
    final data = await _call(
      () => api.post('/api/admin/users/$userId/reset-password'),
    );
    return (data as Map)['password'] as String;
  }

  Future<void> deleteMember(int userId) =>
      _call(() => api.delete('/api/admin/users/$userId'));

  Future<List<Invite>> invites() async {
    final data = await _read('/api/admin/invites') as Map;
    return [
      for (final i in data['invites'] as List)
        Invite.fromJson(i as Map<String, dynamic>),
    ];
  }

  /// For [personId], the code they were already given if it is still valid.
  Future<NewInvite> createInvite({int? personId}) async {
    final data =
        await _call(
              () => api.post('/api/admin/invites', {'personId': ?personId}),
            )
            as Map;
    final email = data['email'] as Map?;
    final error = email?['error'] as Map<String, dynamic>?;
    return (
      code: data['code'] as String,
      expiresAt: DateTime.fromMillisecondsSinceEpoch(data['expiresAt'] as int),
      emailTo: email?['to'] as String?,
      emailError: error == null
          ? null
          : ApiException(200, error['error'] as String, error),
    );
  }

  /// Sends its e-mail again, for an invite valid 14 days at least; the address it left for.
  Future<String> sendInvite(String code) async {
    final data = await _call(() => api.post('/api/admin/invites/$code/send'));
    return (data as Map)['to'] as String;
  }

  Future<void> extendInvite(String code) =>
      _call(() => api.post('/api/admin/invites/$code/extend'));

  Future<void> deleteInvite(String code) =>
      _call(() => api.delete('/api/admin/invites/$code'));

  static const _inviteTemplate = '/api/admin/invites/template';

  Future<EmailTemplate> inviteTemplate() => _template(_inviteTemplate);

  Future<void> setInviteTemplate(EmailText text) =>
      _setTemplate(_inviteTemplate, text);

  String _ofYear(String path, int? yearId) =>
      yearId == null ? path : '$path?yearId=$yearId';

  ScoutYear? _year(dynamic year) =>
      year == null ? null : ScoutYear.fromJson(year as Map<String, dynamic>);

  /// In the scout year [yearId], the current one if null, as for the sections and the délégués.
  Future<Registry> registry(int? yearId) async {
    final data = await _read(_ofYear('/api/members', yearId)) as Map;
    final last = data['lastDeskImport'] as Map<String, dynamic>?;
    return (
      year: _year(data['year']),
      years: [
        for (final y in data['years'] as List)
          ScoutYear.fromJson(y as Map<String, dynamic>),
      ],
      sections: [
        for (final s in data['sections'] as List)
          Section.fromJson(s as Map<String, dynamic>),
      ],
      people: [
        for (final p in (data['people'] as List).cast<Map<String, dynamic>>())
          (
            person: Person.fromJson(p),
            sections: [for (final s in p['sections'] as List) s as String],
            memberships: [
              for (final m
                  in (p['memberships'] as List).cast<Map<String, dynamic>>())
                (
                  sectionId: m['sectionId'] as int,
                  name: m['name'] as String,
                  branch: Branch.values.byName(m['branch'] as String),
                  functions: [
                    for (final f in m['functions'] as List) f as String,
                  ],
                  patrol: m['patrol'] as String?,
                  leadsPatrol: m['leadsPatrol'] == true,
                  sectionYear: sectionYearFrom(m['sectionYear']),
                  treasurer: m['treasurer'] == true,
                ),
            ],
          ),
      ],
      delegates: data['delegates'] as int?,
      canImport: data['canImport'] == true,
      linked: data['linked'] == true,
      lastDeskImport: last == null ? null : DeskImportDone.fromJson(last),
    );
  }

  Future<({ScoutYear? year, Section section, List<Person> people})>
  sectionPeople(int sectionId, int? yearId) async {
    final data =
        await _read(_ofYear('/api/members/sections/$sectionId', yearId)) as Map;
    return (
      year: _year(data['year']),
      section: Section.fromJson(data['section'] as Map<String, dynamic>),
      people: [
        for (final p in data['people'] as List)
          Person.fromJson(p as Map<String, dynamic>),
      ],
    );
  }

  /// Puts an animé of a section in the sizaine or patrouille [patrol], a new one if it has none of
  /// that name, or in none; [leads]: as its sizenier or its chef de patrouille.
  Future<void> setPatrol(
    int sectionId,
    int personId,
    String? patrol, {
    required bool leads,
    required int yearId,
  }) => _call(
    () => api.patch(
      '/api/members/sections/$sectionId/people/$personId/patrol',
      {'yearId': yearId, 'patrol': patrol, 'leads': leads},
    ),
  );

  /// Says which year an animé is in, in a section, in the scout year [yearId]; the later ones count
  /// from it.
  Future<void> setSectionYear(
    int sectionId,
    int personId,
    int sectionYear, {
    required int yearId,
  }) => _call(
    () => api.patch(
      '/api/members/sections/$sectionId/people/$personId/section-year',
      {'yearId': yearId, 'sectionYear': sectionYear},
    ),
  );

  /// Makes the sizaine or patrouille [name] of [personIds], led by [leaderIds] among them, in the
  /// scout year [yearId]: a new one, or the one named [from] until now, which no one left in it
  /// dissolves.
  Future<void> definePatrol(
    int sectionId, {
    required int yearId,
    required String? from,
    required String name,
    required List<int> personIds,
    required List<int> leaderIds,
  }) => _call(
    () => api.patch('/api/members/sections/$sectionId/patrols', {
      'yearId': yearId,
      'from': from,
      'name': name,
      'personIds': personIds,
      'leaderIds': leaderIds,
    }),
  );

  /// The délégués and suppléants délégués, [Person.functions] their roles, with the sections they
  /// lead.
  Future<({ScoutYear? year, List<PersonInSections> people})> delegates(
    int? yearId,
  ) async {
    final data = await _read(_ofYear('/api/members/delegates', yearId)) as Map;
    return (
      year: _year(data['year']),
      people: [
        for (final p
            in (data['delegates'] as List).cast<Map<String, dynamic>>())
          (
            person: Person.fromJson(p),
            sections: [for (final s in p['sections'] as List) s as String],
          ),
      ],
    );
  }

  /// What importing [file] into the scout year [yearId] would do; with [apply], done.
  Future<DeskImport> deskImport(
    Uint8List file, {
    required int yearId,
    required bool apply,
  }) async => DeskImport.fromJson(
    await _call(
          () => api.post('/api/members/desk-import', {
            'file': base64Encode(file),
            'yearId': yearId,
            'apply': apply,
          }),
        )
        as Map<String, dynamic>,
  );

  /// [userId] null unlinks.
  Future<void> linkPerson(int personId, int? userId) =>
      _call(() => api.patch('/api/admin/people/$personId', {'userId': userId}));

  /// Empty: not chosen yet.
  Future<void> setCubTotem(int personId, String name) =>
      _call(() => api.patch('/api/admin/people/$personId', {'cubTotem': name}));

  Future<void> setTreasurer(int sectionId, int personId, bool treasurer) =>
      _call(
        () => api.patch('/api/admin/sections/$sectionId/people/$personId', {
          'treasurer': treasurer,
        }),
      );

  /// The scout years, the sections whose books the member may read with their activities, whether
  /// they are of the unit staff and one of its treasurers, and whether their account is linked to a
  /// member.
  Future<
    ({
      List<ScoutYear> years,
      List<Activity> activities,
      List<ComptaSection> sections,
      bool unitTreasurer,
      bool unitStaff,
      bool linked,
      bool driveLinked,
    })
  >
  compta() async {
    final data = await _read('/api/compta') as Map;
    return (
      years: [
        for (final y in data['years'] as List)
          ScoutYear.fromJson(y as Map<String, dynamic>),
      ],
      activities: [
        for (final a in data['activities'] as List)
          Activity.fromJson(a as Map<String, dynamic>),
      ],
      sections: [
        for (final s in data['sections'] as List)
          ComptaSection.fromJson(s as Map<String, dynamic>),
      ],
      unitTreasurer: data['unitTreasurer'] == true,
      unitStaff: data['unitStaff'] == true,
      linked: data['linked'] == true,
      driveLinked: data['driveLinked'] == true,
    );
  }

  /// The unit's families, each member with what they owe or are owed in the scout year [yearId].
  Future<({ScoutYear year, List<Family> families})> families(int yearId) async {
    final data = await _read('/api/compta/years/$yearId/families') as Map;
    return (
      year: ScoutYear.fromJson(data['year'] as Map<String, dynamic>),
      families: [
        for (final f in data['families'] as List)
          Family.fromJson(f as Map<String, dynamic>),
      ],
    );
  }

  Map<String, dynamic> _bankAccountBody(BankAccountFields f) => {
    'name': f.name,
    'holder': f.holder,
    'iban': f.iban,
    'openingBalance': f.openingBalance,
  };

  Future<void> addBankAccount(int sectionId, BankAccountFields f) => _call(
    () => api.post(
      '/api/compta/sections/$sectionId/bank-accounts',
      _bankAccountBody(f),
    ),
  );

  Future<void> updateBankAccount(int id, BankAccountFields f) => _call(
    () => api.patch('/api/compta/bank-accounts/$id', _bankAccountBody(f)),
  );

  Future<void> setCashOpeningBalance(int sectionId, int openingBalance) =>
      _call(
        () => api.patch('/api/compta/sections/$sectionId/cash', {
          'openingBalance': openingBalance,
        }),
      );

  /// The new activity's id.
  Future<int> addActivity(int sectionId, int yearId, String name) async =>
      ((await _call(
                () => api.post('/api/compta/sections/$sectionId/activities', {
                  'yearId': yearId,
                  'name': name,
                }),
              ))
              as Map)['id']
          as int;

  Future<void> addCommonActivity(
    int yearId,
    String name,
    List<int> sectionIds,
  ) => _call(
    () => api.post('/api/compta/activities', {
      'yearId': yearId,
      'name': name,
      'sectionIds': sectionIds,
    }),
  );

  /// The names of the common activities copied, and of those the year already had.
  Future<({List<String> copied, List<String> kept})> copyCommonActivities(
    int fromYearId,
    int toYearId,
  ) async {
    final data =
        await _call(
              () => api.post('/api/compta/activities/copy', {
                'fromYearId': fromYearId,
                'toYearId': toYearId,
              }),
            )
            as Map;
    List<String> names(Object? list) => [
      for (final n in list as List) n as String,
    ];
    return (copied: names(data['copied']), kept: names(data['kept']));
  }

  /// [sectionIds] for a common activity only.
  Future<void> updateActivity(int id, String name, {List<int>? sectionIds}) =>
      _call(
        () => api.patch('/api/compta/activities/$id', {
          'name': name,
          'sectionIds': ?sectionIds,
        }),
      );

  /// Closes, or reopens, the activity [id] in the section [sectionId] only.
  Future<void> closeActivity(int sectionId, int id, {required bool closed}) =>
      _call(
        () => api.patch(
          '/api/compta/sections/$sectionId/activities/$id/closed',
          {'closed': closed},
        ),
      );

  /// The section [sectionId] lists its activities of the year in the order of [ids].
  Future<void> orderActivities(int sectionId, int yearId, List<int> ids) =>
      _call(
        () => api.patch(
          '/api/compta/sections/$sectionId/years/$yearId/activities/order',
          {'activityIds': ids},
        ),
      );

  /// The common activities of the year are in the order of [ids], in each section without one of its
  /// own too.
  Future<void> orderCommonActivities(int yearId, List<int> ids) => _call(
    () => api.patch('/api/compta/years/$yearId/activities/order', {
      'activityIds': ids,
    }),
  );

  Future<void> deleteActivity(int id) =>
      _call(() => api.delete('/api/compta/activities/$id'));

  /// The common activity [id] becomes one of its own for each section with expenses or income in it.
  Future<void> splitActivity(int id) =>
      _call(() => api.post('/api/compta/activities/$id/split', {}));

  Future<void> deleteBankAccount(int id) =>
      _call(() => api.delete('/api/compta/bank-accounts/$id'));

  /// The unit's categories, by name, and whether the member is a treasurer of the unit staff, who
  /// alone changes them.
  Future<({List<ComptaCategory> categories, bool unitTreasurer})>
  categories() async {
    final data = await _read('/api/compta/categories') as Map;
    return (
      categories: [
        for (final c in data['categories'] as List)
          ComptaCategory.fromJson(c as Map<String, dynamic>),
      ],
      unitTreasurer: data['unitTreasurer'] == true,
    );
  }

  Future<void> addCategory(CategoryKind kind, String name) => _call(
    () => api.post('/api/compta/categories', {'kind': kind.name, 'name': name}),
  );

  Future<void> renameCategory(int id, String name) =>
      _call(() => api.patch('/api/compta/categories/$id', {'name': name}));

  Future<void> deleteCategory(int id) =>
      _call(() => api.delete('/api/compta/categories/$id'));

  Future<SectionBooks> books(int sectionId, int yearId) async {
    final data =
        await _read('/api/compta/sections/$sectionId/years/$yearId/entries')
            as Map;
    return (
      section: Section.fromJson(data['section'] as Map<String, dynamic>),
      year: ScoutYear.fromJson(data['year'] as Map<String, dynamic>),
      canWrite: data['canWrite'] == true,
      unitTreasurer: data['unitTreasurer'] == true,
      unitStaff: data['unitStaff'] == true,
      driveLinked: data['driveLinked'] == true,
      activities: [
        for (final a in data['activities'] as List)
          Activity.fromJson(a as Map<String, dynamic>),
      ],
      categories: [
        for (final c in data['categories'] as List)
          ComptaCategory.fromJson(c as Map<String, dynamic>),
      ],
      bankAccounts: [
        for (final a in data['bankAccounts'] as List)
          BankAccount.fromJson(a as Map<String, dynamic>),
      ],
      counterparties: [
        for (final c in data['counterparties'] as List)
          Counterparty.fromJson(c as Map<String, dynamic>),
      ],
      members: _sectionMembers(data['members']),
      entries: [
        for (final e in data['entries'] as List)
          Entry.fromJson(e as Map<String, dynamic>),
      ],
      // A page the device kept before the totems has none.
      totems: {
        for (final MapEntry(:key, :value)
            in (data['totems'] as Map? ?? const {}).entries)
          int.parse(key as String): (value as List).cast<String>(),
      },
      transfers: [
        for (final t in data['transfers'] as List)
          Transfer.fromJson(t as Map<String, dynamic>),
      ],
      balances: {
        for (final b in (data['balances'] as List).cast<Map<String, dynamic>>())
          b['bankAccountId'] as int?: b['amount'] as int,
      },
      balancesOn: DateTime.parse(data['balancesOn'] as String),
      cashOpeningBalance: data['cashOpeningBalance'] as int,
    );
  }

  /// The income and expenses of the scout year [yearId] of the person [counterpartyId] stands for,
  /// in every section the user reads, the latest first.
  Future<List<UnitEntry>> partyEntries(int yearId, int counterpartyId) async {
    final data =
        await _read(
              '/api/compta/years/$yearId/counterparties/$counterpartyId/entries',
            )
            as Map;
    return [
      for (final e in (data['entries'] as List).cast<Map<String, dynamic>>())
        unitEntryFromJson(e),
    ];
  }

  String _reminderPath(int sectionId, int yearId, int counterpartyId) =>
      '/api/compta/sections/$sectionId/years/$yearId/counterparties/$counterpartyId/reminder';

  SentReminder _sentReminder(Map<String, dynamic> j) => (
    sentAt: DateTime.fromMillisecondsSinceEpoch(j['sentAt'] as int),
    to: (j['to'] as List).cast<String>(),
    sentBy: j['sentBy'] as String?,
  );

  /// What a treasurer may write to a debtor or a creditor of the section about the scout year, any
  /// of their counterparties standing for them.
  Future<Reminder> reminder(
    int sectionId,
    int yearId,
    int counterpartyId,
  ) async {
    final data =
        await _read(_reminderPath(sectionId, yearId, counterpartyId)) as Map;
    final preview = data['preview'] as Map<String, dynamic>?;
    return (
      mail: data['mail'] as bool,
      recipients: [
        for (final r
            in (data['recipients'] as List).cast<Map<String, dynamic>>())
          (
            kind: r['kind'] as String?,
            name: r['name'] as String,
            email: r['email'] as String,
          ),
      ],
      preview: preview == null
          ? null
          : (
              subject: preview['subject'] as String,
              text: preview['text'] as String,
              qr: preview['qr'] as String?,
            ),
      sent: [
        for (final s in data['sent'] as List)
          _sentReminder(s as Map<String, dynamic>),
      ],
    );
  }

  /// Sends the reminder to the addresses of [to], among those it may go to.
  Future<void> sendReminder(
    int sectionId,
    int yearId,
    int counterpartyId,
    List<String> to,
  ) => _call(
    () =>
        api.post(_reminderPath(sectionId, yearId, counterpartyId), {'to': to}),
  );

  Map<String, dynamic> _entryBody(EntryFields f) => {
    'date': isoDate(f.date),
    'amount': f.amount,
    'activityId': f.activityId,
    'categories': [
      for (final c in f.categories)
        {'categoryId': c.categoryId, 'amount': c.amount},
    ],
    'description': f.description,
    'counterpartyId': f.counterpartyId,
    'dueOn': ?(f.dueOn == null ? null : isoDate(f.dueOn!)),
    'repaidOn': f.repaidOn == null ? null : isoDate(f.repaidOn!),
    'bankAccountId': f.bankAccountId,
  };

  /// An entry as the server answers it, for the pages to show one that waits to be sent.
  Map<String, dynamic> _waitingEntry(
    int id,
    int sectionId,
    String kind,
    Map<String, dynamic> body,
  ) => {
    'id': id,
    'sectionId': sectionId,
    'kind': kind,
    ...body,
    'batchId': null,
    'receipts': body['receiptId'] == null ? 0 : 1,
    'receiptIds': [?body['receiptId']],
    'waiting': true,
  }..remove('receiptId');

  /// A new entry of the section; an expense entered from the receipt [receiptId] is linked to it,
  /// one entered from the line [bankLineId] of a statement is matched with it.
  Future<void> addEntry(
    int sectionId,
    CategoryKind kind,
    EntryFields f, {
    int? receiptId,
    int? bankLineId,
  }) {
    final body = {
      'kind': kind.name,
      ..._entryBody(f),
      'receiptId': ?receiptId,
      'bankLineId': ?bankLineId,
    };
    return _enter(
      _write(
        WaitingKind.entry,
        'POST',
        '/api/compta/sections/$sectionId/entries',
        body,
        (n) => _waitingEntry(-n, sectionId, kind.name, body),
      ),
    );
  }

  /// The income [f] for each of [personIds], due by them.
  Future<void> addMemberIncomes(
    int sectionId,
    EntryFields f,
    List<int> personIds,
  ) => _call(
    () => api.post('/api/compta/sections/$sectionId/member-incomes', {
      ..._entryBody(f),
      'personIds': personIds,
    }),
  );

  Future<void> updateEntry(int id, EntryFields f) async {
    if (_waitingThat(id) case final w?) {
      w.body!.addAll(_entryBody(f));
      w.shown = _waitingEntry(
        id,
        w.shown['sectionId'] as int,
        w.shown['kind'] as String,
        w.body!,
      );
      return _saveWaiting();
    }
    await _call(
      () => api.patch('/api/compta/entries/${_named(id)}', _entryBody(f)),
    );
  }

  /// The day a debtor paid the entry [id], or its creditor was repaid; null to take it back. All an
  /// entry of a closed activity may still change. [of] tells what it is of where it waits to be
  /// sent (« Cotisation de Mowgli Jungle »).
  Future<void> updateRepaidOn(int id, DateTime? repaidOn, {String? of}) async {
    final day = repaidOn == null ? null : isoDate(repaidOn);
    if (_waitingThat(id) case final w?) {
      w.body!['repaidOn'] = day;
      w.shown['repaidOn'] = day;
      return _saveWaiting();
    }
    final entryId = _named(id);
    await _thenCount(
      _enter(
        _write(
          WaitingKind.repaid,
          'PATCH',
          '/api/compta/entries/$entryId/repaid',
          {'repaidOn': day},
          (_) => {'entryId': entryId, 'repaidOn': day, 'of': of},
        ),
      ),
    );
  }

  /// [personId] for one of the unit's members.
  Future<Counterparty> addCounterparty({
    required CategoryKind kind,
    int? personId,
    required String name,
    String? email,
    String? iban,
  }) async {
    final body = {
      'kind': kind.name,
      'personId': personId,
      'name': name,
      'email': email,
      'iban': iban,
    };
    final w = _write(
      WaitingKind.counterparty,
      'POST',
      '/api/compta/counterparties',
      body,
      (n) => {'id': -n, ...body},
    );
    return Counterparty.fromJson(
      (await _enter(w) ?? w.shown) as Map<String, dynamic>,
    );
  }

  Future<Counterparty> updateCounterparty(
    int id, {
    required String name,
    String? email,
    String? iban,
  }) async {
    final body = {'name': name, 'email': email, 'iban': iban};
    if (_waitingThat(id) case final w?) {
      w.body!.addAll(body);
      w.shown.addAll(body);
      await _saveWaiting();
      return Counterparty.fromJson(w.shown);
    }
    return Counterparty.fromJson(
      await _call(
            () => api.patch('/api/compta/counterparties/${_named(id)}', body),
          )
          as Map<String, dynamic>,
    );
  }

  Future<void> setDefaultBankAccount(int id) =>
      _call(() => api.post('/api/compta/bank-accounts/$id/default', {}));

  Future<void> deleteEntry(int id) async {
    if (_waitingThat(id) case final w?) {
      _waiting.remove(w);
      return _saveWaiting();
    }
    await _call(() => api.delete('/api/compta/entries/${_named(id)}'));
  }

  /// Moves the entries [ids] of the section to the activity [activityId], all of them or none.
  Future<void> moveEntries(int sectionId, List<int> ids, int activityId) =>
      _call(
        () => api.post('/api/compta/sections/$sectionId/entries/move', {
          'entryIds': ids,
          'activityId': activityId,
        }),
      );

  /// Deletes the entries [ids] of the section, all of them or none.
  Future<void> deleteEntries(int sectionId, List<int> ids) => _call(
    () => api.post('/api/compta/sections/$sectionId/entries/delete', {
      'entryIds': ids,
    }),
  );

  Map<String, dynamic> _transferBody(TransferFields f) => {
    'date': isoDate(f.date),
    'amount': f.amount,
    'fromAccountId': f.fromAccountId,
    'toAccountId': f.toAccountId,
    'description': f.description,
  };

  /// One entered from the line [bankLineId] of a statement is matched with it.
  Future<void> addTransfer(
    int sectionId,
    TransferFields f, {
    int? bankLineId,
  }) => _call(
    () => api.post('/api/compta/sections/$sectionId/transfers', {
      ..._transferBody(f),
      'bankLineId': ?bankLineId,
    }),
  );

  Future<void> updateTransfer(int id, TransferFields f) =>
      _call(() => api.patch('/api/compta/transfers/$id', _transferBody(f)));

  Future<void> deleteTransfer(int id) =>
      _call(() => api.delete('/api/compta/transfers/$id'));

  Future<BankLines> bankLines(int accountId, int yearId) async {
    final data =
        await _read('/api/compta/bank-accounts/$accountId/years/$yearId/lines')
            as Map;
    return (
      account: BankAccount.fromJson(data['account'] as Map<String, dynamic>),
      lines: [
        for (final l in data['lines'] as List)
          BankLine.fromJson(l as Map<String, dynamic>),
      ],
      operations: bankOperationsFromJson(data['operations']),
    );
  }

  /// How many lines of [statement] the account did not have yet, and how many it had.
  Future<({int added, int known})> importStatement(
    int accountId,
    BankStatement statement,
  ) async {
    final data =
        await _call(
              () => api.post('/api/compta/bank-accounts/$accountId/lines', {
                'iban': statement.iban,
                'lines': [
                  for (final l in statement.lines)
                    {
                      'reference': l.reference,
                      'date': isoDate(l.date),
                      'amount': l.amount,
                      'label': l.label,
                      'counterpartyName': l.counterpartyName,
                      'counterpartyIban': l.counterpartyIban,
                      'communication': l.communication,
                    },
                ],
              }),
            )
            as Map;
    return (added: data['added'] as int, known: data['known'] as int);
  }

  /// All of [matches], or none.
  Future<void> matchBankLines(int accountId, List<BankMatch> matches) =>
      _thenCount(
        _call(
          () => api.post('/api/compta/bank-accounts/$accountId/matches', {
            'matches': [
              for (final m in matches)
                {
                  'lineId': m.lineId,
                  'entryIds': [for (final o in m.operations) ?o.entryId],
                  'transferIds': [for (final o in m.operations) ?o.transferId],
                  'ignored': m.ignored,
                },
            ],
          }),
        ),
      );

  Future<Receipts> receipts(int sectionId, int yearId) async {
    final data =
        await _read('/api/compta/sections/$sectionId/years/$yearId/receipts')
            as Map;
    return (
      canWrite: data['canWrite'] == true,
      driveLinked: data['driveLinked'] == true,
      receipts: [
        for (final r in data['receipts'] as List)
          Receipt.fromJson(r as Map<String, dynamic>),
      ],
    );
  }

  Map<String, dynamic> _receiptBody(ReceiptFields f) => {
    'name': f.name,
    'date': f.date == null ? null : isoDate(f.date!),
    'amount': f.amount,
  };

  /// [file] is a photo as [shrink] gives it, or a PDF; with what the device read on it, [reading],
  /// it waits for a treasurer to check it, unless they [checked] it already.
  Future<Receipt> addReceipt(
    int sectionId,
    Uint8List file, {
    ReceiptReading? reading,
    ReceiptFields? checked,
  }) async {
    final body = {
      ..._receiptBody(
        checked ?? reading?.fields ?? (name: null, date: null, amount: null),
      ),
      'toReview': reading != null,
      'otherAmounts': reading == null ? const <int>[] : reading.otherAmounts,
    };
    final w = _write(
      WaitingKind.receipt,
      'POST',
      '/api/compta/sections/$sectionId/receipts',
      body,
      (n) => {
        'id': -n,
        'sectionId': sectionId,
        ...body,
        'mediaType': isPdf(file) ? 'application/pdf' : 'image/jpeg',
        'entries': <Object>[],
        'waiting': true,
      },
    );
    return Receipt.fromJson(
      (await _enter(w, file: base64Encode(file)) ?? w.shown)
          as Map<String, dynamic>,
    );
  }

  Future<void> updateReceipt(int id, ReceiptFields fields) async {
    if (_waitingThat(id) case final w?) {
      // As the server does: saved by a treasurer, it is no longer to review.
      final saved = {
        ..._receiptBody(fields),
        'toReview': false,
        'otherAmounts': const <int>[],
      };
      w.body!.addAll(saved);
      w.shown.addAll(saved);
      return _saveWaiting();
    }
    await _call(
      () =>
          api.patch('/api/compta/receipts/${_named(id)}', _receiptBody(fields)),
    );
  }

  /// The receipt once linked to the expense [entryId] of its section.
  Future<Receipt> linkReceipt(int id, int entryId) async => Receipt.fromJson(
    await _call(
          () => api.post('/api/compta/receipts/${_named(id)}/entries', {
            'entryId': _named(entryId),
          }),
        )
        as Map<String, dynamic>,
  );

  Future<Receipt> unlinkReceipt(int id, int entryId) async => Receipt.fromJson(
    await _call(
          () => api.delete(
            '/api/compta/receipts/${_named(id)}/entries/${_named(entryId)}',
          ),
        )
        as Map<String, dynamic>,
  );

  /// With a receipt that waits to be sent, the expenses entered from it stay, without it.
  Future<void> deleteReceipt(int id) async {
    if (_waitingThat(id) case final w?) {
      _waiting.remove(w);
      for (final entry in _waiting) {
        if (entry.body?['receiptId'] != id) continue;
        entry.body!.remove('receiptId');
        entry.shown['receipts'] = 0;
        entry.shown['receiptIds'] = <int>[];
      }
      await _store.remove(_fileStore(w));
      return _saveWaiting();
    }
    await _call(() => api.delete('/api/compta/receipts/${_named(id)}'));
  }

  /// The receipt's photo, or its PDF.
  Future<Uint8List> receiptFile(int id) async {
    if (_waitingThat(id) case final w?) {
      return base64Decode((await _store.read(_fileStore(w)))!);
    }
    return await _call(
          () => api.getBytes('/api/compta/receipts/${_named(id)}/file'),
        )
        as Uint8List;
  }

  Future<String?> _accessCode(String clientId, GoogleAccess access) async {
    final google = googleAuth!;
    await google.initialize(clientId);
    return google.accessCode(access);
  }

  DriveLink? _driveLink(dynamic data) {
    final drive = (data as Map)['drive'] as Map<String, dynamic>?;
    return drive == null ? null : DriveLink.fromJson(drive);
  }

  /// The Google Drive linked for the receipts and the attestations, null when none is.
  Future<DriveLink?> drive() async =>
      _driveLink(await _read('/api/admin/drive'));

  /// Links the Drive of the account picked in Google's window; null if cancelled.
  Future<DriveLink?> linkDrive(String clientId) async {
    final code = await _accessCode(clientId, GoogleAccess.drive);
    if (code == null) return null;
    return _driveLink(
      await _call(() => api.post('/api/admin/drive', {'code': code})),
    );
  }

  /// Makes the folder picked in Google's window the one of the receipts; null if cancelled.
  /// [apiKey] is the server's browser key ([AuthStatus.googleApiKey]).
  Future<DriveLink?> chooseDriveFolder(String clientId, String apiKey) async {
    final google = googleAuth!;
    await google.initialize(clientId);
    final accessToken = await google.driveAccessToken();
    if (accessToken == null) return null;
    final folderId = await pickDriveFolder!(
      accessToken: accessToken,
      apiKey: apiKey,
      // A client id starts with its Google Cloud project's number.
      appId: clientId.split('-').first,
    );
    if (folderId == null) return null;
    return _driveLink(
      await _call(() => api.patch('/api/admin/drive', {'folderId': folderId})),
    );
  }

  Future<void> unlinkDrive() => _call(() => api.delete('/api/admin/drive'));

  Future<RoomsPage> rooms() async {
    final data = await _read('/api/rooms') as Map;
    return (
      reads: data['reads'] as bool,
      decides: data['decides'] as bool,
      linked: data['linked'] as bool,
      calendarLinked: data['calendarLinked'] == true,
      meetingsLinked: data['meetingsLinked'] == true,
      // Absent from a page kept on the device by an earlier version of the app.
      today: DateTime.parse(
        data['today'] as String? ?? isoDate(DateTime.now()),
      ),
      sections: _sections(data['sections']),
      rooms: _roomList(data),
      bookings: _bookings(data),
    );
  }

  List<Booking> _bookings(Map data) => [
    for (final b in data['bookings'] as List)
      Booking.fromJson(b as Map<String, dynamic>),
  ];

  /// The bookings that hold their room on a day from [fromDay] to [toDay], those over too.
  Future<List<Booking>> bookingsBetween(
    DateTime fromDay,
    DateTime toDay,
  ) async => _bookings(
    await _read(
          '/api/rooms/bookings?fromDay=${isoDate(fromDay)}&toDay=${isoDate(toDay)}',
        )
        as Map,
  );

  List<Room> _roomList(Map data) => [
    for (final r in data['rooms'] as List)
      Room.fromJson(r as Map<String, dynamic>),
  ];

  Future<void> bookRoom(
    int roomId, {
    required int sectionId,
    required String title,
    required DateTime startsAt,
    required DateTime endsAt,
  }) => _call(
    () => api.post('/api/rooms/$roomId/bookings', {
      'sectionId': sectionId,
      'title': title,
      'startsAt': isoTime(startsAt),
      'endsAt': isoTime(endsAt),
    }),
  );

  Future<void> decideBooking(int id, {required bool accept}) => _thenCount(
    _call(
      () => api.post('/api/rooms/bookings/$id/decision', {'accept': accept}),
    ),
  );

  Future<void> cancelBooking(int id) =>
      _call(() => api.delete('/api/rooms/bookings/$id'));

  Future<TasksPage> tasks() async {
    final data = await _read('/api/tasks') as Map;
    return (
      reads: data['reads'] as bool,
      plans: data['plans'] as bool,
      linked: data['linked'] as bool,
      calendarLinked: data['calendarLinked'] as bool,
      meetingsLinked: data['meetingsLinked'] == true,
      today: DateTime.parse(data['today'] as String),
      sections: _sections(data['sections']),
      everySection: _sections(data['everySection']),
      invitable: _sections(data['invitable']),
      fixedTasks: _fixedTasks(data),
      tasks: _tasks(data),
      turns: _turns(data),
    );
  }

  List<Section> _sections(dynamic list) => [
    for (final s in list as List) Section.fromJson(s as Map<String, dynamic>),
  ];

  List<FixedTask> _fixedTasks(Map data) => [
    for (final f in data['fixedTasks'] as List)
      FixedTask.fromJson(f as Map<String, dynamic>),
  ];

  List<Task> _tasks(Map data) => [
    for (final t in data['tasks'] as List)
      Task.fromJson(t as Map<String, dynamic>),
  ];

  List<TaskTurn> _turns(Map data) => [
    for (final t in data['turns'] as List)
      TaskTurn.fromJson(t as Map<String, dynamic>),
  ];

  /// The turns with a day from [fromDay] to [toDay], those done long ago too.
  Future<PeriodTurns> turnsBetween(DateTime fromDay, DateTime toDay) async {
    final data =
        await _read(
              '/api/tasks/turns?fromDay=${isoDate(fromDay)}&toDay=${isoDate(toDay)}',
            )
            as Map;
    return (tasks: _tasks(data), turns: _turns(data));
  }

  /// The unit's meetings held on a day from [fromDay] to [toDay], the first to start first.
  Future<List<Meeting>> meetings(DateTime fromDay, DateTime toDay) async {
    final data =
        await _call(
              () => api.get(
                '/api/tasks/meetings?fromDay=${isoDate(fromDay)}&toDay=${isoDate(toDay)}',
              ),
            )
            as Map;
    return [
      for (final m in data['meetings'] as List)
        Meeting.fromJson(m as Map<String, dynamic>),
    ];
  }

  /// The fixed task [fixedTaskId], or one named [name], from [fromDay] to [toDay], whose turns, [turnWeeks] long each, or the whole period for
  /// one, go to the sections of [sectionIds] one after the other; it is not done on [skippedDays].
  /// With [turnStarts], the days the unit meets, a turn goes from one of them to the next instead.
  Future<void> planTask({
    required String? name,
    required List<dynamic>? description,
    required int? fixedTaskId,
    required int? weekday,
    required String? startsAt,
    required String? endsAt,
    required DateTime fromDay,
    required DateTime toDay,
    required List<DateTime> skippedDays,
    required int? turnWeeks,
    required List<DateTime>? turnStarts,
    required List<int> sectionIds,
  }) => _call(
    () => api.post('/api/tasks', {
      'name': name,
      'description': description,
      'fixedTaskId': fixedTaskId,
      'weekday': weekday,
      'startsAt': startsAt,
      'endsAt': endsAt,
      'fromDay': isoDate(fromDay),
      'toDay': isoDate(toDay),
      'skippedDays': [for (final d in skippedDays) isoDate(d)],
      'turnWeeks': turnWeeks,
      'turnStarts': turnStarts?.map(isoDate).toList(),
      'sectionIds': sectionIds,
    }),
  );

  Future<void> changeTask(
    int id, {
    required String? name,
    required List<dynamic>? description,
    required int? fixedTaskId,
    required String? startsAt,
    required String? endsAt,
  }) => _call(
    () => api.patch('/api/tasks/$id', {
      'name': name,
      'description': description,
      'fixedTaskId': fixedTaskId,
      'startsAt': startsAt,
      'endsAt': endsAt,
    }),
  );

  /// With its turns.
  Future<void> removeTask(int id) => _call(() => api.delete('/api/tasks/$id'));

  Future<void> giveTurn(int id, {required int sectionId}) =>
      _call(() => api.patch('/api/tasks/turns/$id', {'sectionId': sectionId}));

  Future<void> changeTurnDays(
    int id, {
    required int? weekday,
    required DateTime fromDay,
    required DateTime toDay,
    required List<DateTime> skippedDays,
  }) => _call(
    () => api.post('/api/tasks/turns/$id/days', {
      'weekday': weekday,
      'fromDay': isoDate(fromDay),
      'toDay': isoDate(toDay),
      'skippedDays': [for (final d in skippedDays) isoDate(d)],
    }),
  );

  Future<void> removeTurn(int id) =>
      _call(() => api.delete('/api/tasks/turns/$id'));

  /// Done on [doneOn], or not done after all when null.
  Future<void> turnDone(int id, DateTime? doneOn) => _thenCount(
    _call(
      () => api.post('/api/tasks/turns/$id/done', {
        'doneOn': doneOn == null ? null : isoDate(doneOn),
      }),
    ),
  );

  /// The secret of the link by which the turn is proposed to another section, the same until the
  /// turn is taken over or the offer withdrawn.
  Future<String> offerTurn(int id) async {
    final data = await _call(() => api.post('/api/tasks/turns/$id/offer'));
    return (data as Map)['offer'] as String;
  }

  Future<void> withdrawOffer(int id) =>
      _call(() => api.delete('/api/tasks/turns/$id/offer'));

  /// Notifies the animateurs of these sections that the turn is offered to them.
  Future<void> inviteToTurn(int id, List<int> sectionIds) => _call(
    () => api.post('/api/tasks/turns/$id/invite', {'sectionIds': sectionIds}),
  );

  /// Where the link of the offer [token] leads: this server's own web application.
  String offerLink(String token) =>
      '${serverUrl.replaceAll(RegExp(r'/+$'), '')}/tasks/offers/$token';

  Future<TurnOffer> turnOffer(String token) async {
    final data = await _call(() => api.get('/api/tasks/offers/$token')) as Map;
    return (
      turn: TaskTurn.fromJson(data['turn'] as Map<String, dynamic>),
      own: data['own'] as bool,
      sections: _sections(data['sections']),
      turns: _turns(data),
      tasks: _tasks(data),
    );
  }

  /// [sectionId] takes over the turn offered, and gives its own turn [turnId] in return, if any.
  Future<void> acceptOffer(
    String token, {
    required int sectionId,
    required int? turnId,
  }) => _thenCount(
    _call(
      () => api.post('/api/tasks/offers/$token', {
        'sectionId': sectionId,
        'turnId': turnId,
      }),
    ),
  );

  /// How many notifications the member has not read.
  int get unread => _unread;
  var _unread = 0;

  /// How many of them, read or not, ask for something still to do.
  int get toDo => _toDo;
  var _toDo = 0;

  /// Not without a connection: they are counted once the server answers again.
  Future<void> countNotifications() async {
    if (_offline) return;
    try {
      _setCounts(await _call(() => api.get('/api/notifications/unread')));
    } on ApiException {
      // Counted again on the next page.
    }
  }

  void _setCounts(dynamic data) {
    _unread = (data as Map)['unread'] as int;
    _toDo = data['toDo'] as int;
    notifyListeners();
  }

  /// [write] may do what a notification asks for, on a page the member stays on.
  Future<void> _thenCount(Future<void> write) async {
    await write;
    unawaited(countNotifications());
  }

  /// The last first.
  Future<List<AppNotification>> notifications() async {
    final data = await _read('/api/notifications') as Map;
    return [
      for (final n in (data['notifications'] as List).cast<Map>())
        (
          id: n['id'] as int,
          title: n['title'] as String,
          body: n['body'] as String,
          url: n['url'] as String,
          at: DateTime.fromMillisecondsSinceEpoch(n['at'] as int),
          read: n['read'] as bool,
          // A page the device kept before the requests to do has none.
          toDo: n['toDo'] as bool? ?? false,
          until: n['until'] as String?,
        ),
    ];
  }

  /// The member has dealt with those of [ids], which only inform, and no longer has them in the
  /// list; or, not [dismissed], has them again.
  Future<void> dismissNotifications(
    List<int> ids, {
    required bool dismissed,
  }) async => _setCounts(
    await _call(
      () => api.post('/api/notifications/dismissed', {
        'ids': ids,
        'dismissed': dismissed,
      }),
    ),
  );

  /// The member has read their notifications, up to [upTo], the last they were shown; an
  /// administrator signed in as them leaves them unread.
  Future<void> readNotifications({required int upTo}) async {
    if (impersonating) return;
    try {
      _setCounts(
        await _call(() => api.post('/api/notifications/read', {'upTo': upTo})),
      );
    } on ApiException {
      // Read the next time the member opens them.
    }
  }

  /// Those the member owes most first.
  Future<List<Debt>> debts() async {
    final data = await _read('/api/me/debts') as Map;
    List<DebtLine> lines(dynamic list) => [
      for (final l in (list as List).cast<Map>())
        (
          date: DateTime.parse(l['date'] as String),
          amount: l['amount'] as int,
          description: l['description'] as String,
          activity: l['activity'] as String,
        ),
    ];
    return [
      for (final d in (data['sections'] as List).cast<Map>())
        (
          section: Section.fromJson(d['section'] as Map<String, dynamic>),
          name: d['name'] as String,
          due: lines(d['due']),
          owed: lines(d['owed']),
          balance: d['balance'] as int,
          account: switch (d['account']) {
            final Map a => (
              holder: a['holder'] as String,
              iban: a['iban'] as String,
            ),
            _ => null,
          },
          qr: d['qr'] as String?,
        ),
    ];
  }

  /// Those that concern the member.
  Future<List<NotificationType>> notificationTypes() async {
    final data = await _read('/api/notifications/types') as Map;
    return [
      for (final t in (data['types'] as List).cast<Map>())
        (
          id: t['id'] as String,
          group: t['group'] as String,
          title: t['title'] as String,
          detail: t['detail'] as String,
          on: t['on'] as bool,
        ),
    ];
  }

  Future<void> setNotificationType(String id, bool on) =>
      _call(() => api.patch('/api/notifications/types/$id', {'on': on}));

  /// Whether this device receives the member's notifications; null where it shows
  /// none. A device that does is the member's from now on, whoever asked for them on it: an
  /// administrator signed in as a member keeps theirs.
  Future<bool?> notified() async {
    final device = push;
    if (device == null || !device.supported || impersonating) return null;
    if (device.throughFirebase && (await _pushSetup())['app'] != true) {
      return null;
    }
    final subscription = await device.subscription();
    if (subscription == null) return false;
    await _register(subscription);
    return true;
  }

  /// A device that asked for the notifications tells the server how it is reached now: Firebase
  /// and the push services change that at times.
  Future<void> _keepNotified() async {
    try {
      await notified();
    } catch (_) {
      // Told at the next start, or in Mon compte.
    }
  }

  /// « key »: what a browser subscribes under; « app »: whether the server reaches the Android app.
  Future<Map> _pushSetup() async =>
      await _call(() => api.get('/api/push')) as Map;

  Future<void> _register(PushSubscription subscription) =>
      _call(() => api.post('/api/push/devices', subscription));

  /// Asks for the notifications on this device, or gives them up. False when the member, or their
  /// browser, refuses them.
  Future<bool> setNotified(bool on) async {
    final device = push!;
    if (on) {
      final setup = await _pushSetup();
      final subscription = await device.subscribe(setup['key'] as String);
      if (subscription == null) return false;
      await _register(subscription);
      return true;
    }
    final subscription = await device.subscription();
    if (subscription == null) return true;
    // First on the device: a server that is not told now learns it from the push service.
    await device.unsubscribe();
    final by = subscription.containsKey('token') ? 'token' : 'endpoint';
    await _call(
      () => api.delete(
        '/api/push/devices?$by=${Uri.encodeQueryComponent(subscription[by]!)}',
      ),
    );
    return true;
  }

  /// A notification for the member to see that their devices receive them: on how many it was sent.
  Future<int> tryNotification() async {
    final data = await _call(() => api.post('/api/push/test')) as Map;
    return data['sent'] as int;
  }

  /// The Google Calendar of the rooms an administrator linked, null when none is.
  Future<CalendarLink?> calendarLink() async =>
      _calendarLink(await _read('/api/admin/calendar'));

  /// The account an administrator linked for the meetings, null when none is.
  Future<MeetingsLink?> meetingsLink() async =>
      _meetingsLink(await _read('/api/admin/meetings'));

  MeetingsLink? _meetingsLink(dynamic data) {
    final meetings = (data as Map)['meetings'] as Map<String, dynamic>?;
    return meetings == null ? null : MeetingsLink.fromJson(meetings);
  }

  CalendarLink? _calendarLink(dynamic data) {
    final calendar = (data as Map)['calendar'] as Map<String, dynamic>?;
    return calendar == null ? null : CalendarLink.fromJson(calendar);
  }

  /// A new room with [id] null.
  Future<void> saveRoom(
    int? id, {
    required String name,
    required bool needsApproval,
    required int color,
  }) {
    final body = {'name': name, 'needsApproval': needsApproval, 'color': color};
    return _call(
      () => id == null
          ? api.post('/api/rooms', body)
          : api.patch('/api/rooms/$id', body),
    );
  }

  Future<void> deleteRoom(int id) => _call(() => api.delete('/api/rooms/$id'));

  /// A new fixed task with [id] null.
  Future<void> saveFixedTask(
    int? id, {
    required String name,
    required String icon,
    required int color,
    required List<dynamic>? description,
  }) {
    final body = {
      'name': name,
      'icon': icon,
      'color': color,
      'description': description,
    };
    return _call(
      () => id == null
          ? api.post('/api/fixed-tasks', body)
          : api.patch('/api/fixed-tasks/$id', body),
    );
  }

  Future<void> deleteFixedTask(int id) =>
      _call(() => api.delete('/api/fixed-tasks/$id'));

  /// Links the calendar of the account picked in Google's window; null if cancelled.
  Future<CalendarLink?> linkCalendar(String clientId) async {
    final code = await _accessCode(clientId, GoogleAccess.calendar);
    if (code == null) return null;
    return _calendarLink(
      await _call(() => api.post('/api/admin/calendar', {'code': code})),
    );
  }

  /// The calendars of the rooms the account linked has already.
  Future<List<FoundCalendar>> foundCalendars() async {
    final data =
        await _call(() => api.get('/api/admin/calendar/calendars')) as Map;
    return [
      for (final c in data['calendars'] as List)
        (
          id: (c as Map)['id'] as String,
          firstDay: switch (c['firstDay']) {
            final String day => DateTime.parse(day),
            _ => null,
          },
        ),
    ];
  }

  /// Shows the bookings and the tasks in [calendarId], or in a new calendar if null.
  Future<CalendarLink?> chooseCalendar(String? calendarId) async =>
      _calendarLink(
        await _call(
          () => api.patch('/api/admin/calendar', {'calendarId': calendarId}),
        ),
      );

  /// Sends the calendar what it has yet to receive.
  Future<CalendarLink?> sendToCalendar() async => _calendarLink(
    await _call(() => api.post('/api/admin/calendar/send', {})),
  );

  Future<void> unlinkCalendar() =>
      _call(() => api.delete('/api/admin/calendar'));

  /// Links the account picked in Google's window for the meetings; null if cancelled.
  Future<MeetingsLink?> linkMeetings(String clientId) async {
    final code = await _accessCode(clientId, GoogleAccess.meetings);
    if (code == null) return null;
    return _meetingsLink(
      await _call(() => api.post('/api/admin/meetings', {'code': code})),
    );
  }

  /// The calendars the account linked for the meetings reads.
  Future<List<CalendarChoice>> meetingsCalendars() async {
    final data =
        await _call(() => api.get('/api/admin/meetings/calendars')) as Map;
    return [
      for (final c in data['calendars'] as List)
        (id: (c as Map)['id'] as String, name: c['name'] as String),
    ];
  }

  Future<MeetingsLink?> chooseMeetingsCalendar(String calendarId) async =>
      _meetingsLink(
        await _call(
          () => api.patch('/api/admin/meetings', {'calendarId': calendarId}),
        ),
      );

  /// Keeps the drafts of the schedule in the calendar [calendarId], in none if null.
  Future<MeetingsLink?> chooseDraftCalendar(String? calendarId) async =>
      _meetingsLink(
        await _call(
          () => api.patch('/api/admin/meetings/draft', {
            'calendarId': calendarId,
          }),
        ),
      );

  /// Sends the calendar of the meetings what it has yet to receive of the schedule.
  Future<MeetingsLink?> sendToMeetings() async => _meetingsLink(
    await _call(() => api.post('/api/admin/meetings/send', {})),
  );

  Future<void> unlinkMeetings() =>
      _call(() => api.delete('/api/admin/meetings'));

  /// Where the server sends its e-mails, null when it sends none, and the latest it was asked to
  /// send, the last first.
  Future<({MailSetup? setup, List<SentEmail> emails})> mail() async {
    final data = await _read('/api/admin/mail') as Map;
    final setup = data['mail'] as Map<String, dynamic>?;
    return (
      setup: setup == null ? null : MailSetup.fromJson(setup),
      emails: [
        for (final e in data['emails'] as List)
          SentEmail.fromJson(e as Map<String, dynamic>),
      ],
    );
  }

  /// Sends the administrator an e-mail at their own address.
  Future<void> sendTestEmail() => _call(() => api.post('/api/admin/mail/test'));

  /// The sections whose sales the member reads, those they lead first, and whether their account
  /// is linked to a member.
  Future<({List<SalesSection> sections, bool linked})> salesSections() async {
    final data = await _read('/api/sales') as Map;
    return (
      sections: [
        for (final s in data['sections'] as List)
          SalesSection.fromJson(s as Map<String, dynamic>),
      ],
      linked: data['linked'] == true,
    );
  }

  Future<Shop> shop(int sectionId) async {
    final data = await _read('/api/sales/sections/$sectionId') as Map;
    final account = data['account'] as Map<String, dynamic>?;
    return (
      section: Section.fromJson(data['section'] as Map<String, dynamic>),
      canSell: data['canSell'] == true,
      canValidate: data['canValidate'] == true,
      driveLinked: data['driveLinked'] == true,
      lists: [
        // Absent from a page the device kept before the lists: its articles are all in this one.
        for (final l
            in (data['lists'] as List? ??
                    const [
                      {'id': 0, 'name': 'Articles', 'onSale': true},
                    ])
                .cast<Map>())
          (
            id: l['id'] as int,
            name: l['name'] as String,
            onSale: l['onSale'] as bool,
          ),
      ],
      articles: [
        for (final a in data['articles'] as List)
          Article.fromJson(a as Map<String, dynamic>),
      ],
      account: account == null
          ? null
          : (
              id: account['id'] as int,
              name: account['name'] as String,
              holder: account['holder'] as String?,
              iban: account['iban'] as String,
            ),
      members: [
        // Absent from a page the device kept before the sales on credit.
        for (final m in data['members'] as List? ?? const [])
          PersonSummary.fromJson(m as Map<String, dynamic>),
      ],
      sales: [
        for (final s in data['sales'] as List)
          Sale.fromJson(s as Map<String, dynamic>),
      ],
      years: [
        for (final y in data['years'] as List)
          ScoutYear.fromJson(y as Map<String, dynamic>),
      ],
      activities: [
        for (final a in (data['activities'] as List).cast<Map>())
          (
            id: a['id'] as int,
            yearId: a['yearId'] as int,
            name: a['name'] as String,
            closed: a['closed'] as bool,
          ),
      ],
      categories: [
        for (final c in data['categories'] as List)
          ComptaCategory.fromJson(c as Map<String, dynamic>),
      ],
    );
  }

  Future<void> addList(int sectionId, String name) => _call(
    () => api.post('/api/sales/sections/$sectionId/lists', {
      'name': name,
      'onSale': true,
    }),
  );

  Future<void> updateList(
    ArticleList list, {
    required String name,
    required bool onSale,
  }) => _call(
    () => api.patch('/api/sales/lists/${list.id}', {
      'name': name,
      'onSale': onSale,
    }),
  );

  Future<void> deleteList(int id) =>
      _call(() => api.delete('/api/sales/lists/$id'));

  Map<String, dynamic> _articleBody(ArticleFields f) => {
    'listIds': f.listIds,
    'name': f.name,
    'price': f.price,
    'activityId': f.activityId,
    'categoryId': f.categoryId,
    'onSale': f.onSale,
    if (f.image case (:final jpeg))
      'image': jpeg == null ? null : base64Encode(jpeg),
  };

  /// Kept on the device for good: another image of the article has another [id].
  Future<Uint8List> articleImage(int id) async {
    final key = '$_imageKey$id';
    if (await _store.read(key) case final kept?) return base64Decode(kept);
    final image =
        await _call(() => api.getBytes('/api/sales/images/$id')) as Uint8List;
    await _store.write(key, base64Encode(image));
    return image;
  }

  Future<void> addArticle(int sectionId, ArticleFields f) => _call(
    () => api.post(
      '/api/sales/sections/$sectionId/articles',
      _articleBody(f),
      Api.uploadTimeout,
    ),
  );

  Future<void> updateArticle(int id, ArticleFields f) => _call(
    () => api.patch(
      '/api/sales/articles/$id',
      _articleBody(f),
      Api.uploadTimeout,
    ),
  );

  Future<void> putArticleOnSale(int id, bool onSale) => _call(
    () => api.post('/api/sales/articles/$id/on-sale', {'onSale': onSale}),
  );

  /// Each of [articleIds] into the activity [activityId].
  Future<void> moveArticles(
    int sectionId,
    List<int> articleIds,
    int activityId,
  ) => _call(
    () => api.post('/api/sales/sections/$sectionId/articles/activity', {
      'articleIds': articleIds,
      'activityId': activityId,
    }),
  );

  Future<void> deleteArticle(int id) =>
      _call(() => api.delete('/api/sales/articles/$id'));

  /// A sale of [quantities], by article id, made today in [shop]: it waits to be paid. Without a
  /// connection, it is called by a reference drawn here, in place of the number the server gives,
  /// and its QR code is written here, for the section's account as the device kept it.
  Future<Sale> sell(Shop shop, Map<int, int> quantities) async {
    final sectionId = shop.section.id;
    final sold = [
      for (final a in shop.articles)
        if (quantities[a.id] case final quantity?) (a, quantity),
    ];
    // What the server makes a numbered sale of; with the reference, the one it is called by. Sent
    // first without it, then, its answer lost, kept with it: should the first have arrived, the
    // sale has the server's number, whatever the buyer's QR code said.
    final numbered = {
      'date': isoDate(DateTime.now()),
      'lines': [
        for (final (a, quantity) in sold)
          {'articleId': a.id, 'quantity': quantity},
      ],
    };
    final reference = newSaleReference(_random);
    final amount = sold.fold(0, (sum, s) => sum + s.$1.price * s.$2);
    final description =
        'Vente $reference : ${sold.map((s) => '${s.$2} × ${s.$1.name}').join(', ')}';
    final account = shop.account;
    final w = _write(
      WaitingKind.sale,
      'POST',
      '/api/sales/sections/$sectionId/sales',
      {...numbered, 'reference': reference},
      (n) => {
        'id': -n,
        'reference': reference,
        'sectionId': sectionId,
        'date': numbered['date'],
        'amount': amount,
        'lines': [
          for (final (i, (a, quantity)) in sold.indexed)
            {
              'id': -(n * 1000 + i),
              'articleId': a.id,
              'name': a.name,
              'price': a.price,
              'quantity': quantity,
              'activityId': a.activityIssue == null ? a.activityId : null,
              'categoryId': a.categoryId,
              'entryId': null,
            },
        ],
        'description': cutDescription(description),
        'bankAccountId': account?.id,
        'paid': false,
        'debtor': null,
        'seller': user!.name,
        'qr': switch (account) {
          (:final holder?, :final iban, id: _, name: _) => epc(
            holder: holder,
            iban: iban,
            amount: amount,
            communication: sepa(description),
          ),
          _ => null,
        },
        'waiting': true,
      },
    );
    return Sale.fromJson(
      (await _enter(w, now: numbered) ?? w.shown) as Map<String, dynamic>,
    );
  }

  /// Paid by a transfer to the account of its QR code, or in [cash].
  Future<void> salePaid(Sale sale, {required bool cash}) async {
    if (_waitingThat(sale.id) case final w?) {
      w.body!['paid'] = {'cash': cash};
      w.shown.addAll({
        'paid': true,
        'qr': null,
        if (cash) 'bankAccountId': null,
      });
      return _saveWaiting();
    }
    final id = _named(sale.id);
    await _enter(
      _write(
        WaitingKind.salePaid,
        'POST',
        '/api/sales/$id/paid',
        {'cash': cash},
        (_) => {
          'saleId': id,
          'sectionId': sale.sectionId,
          'number': sale.number,
          'cash': cash,
        },
      ),
    );
  }

  /// On credit to [member], who owes it to the section once a treasurer validates it.
  Future<void> sellOnCredit(Sale sale, PersonSummary member) async {
    if (_waitingThat(sale.id) case final w?) {
      w.body!['credit'] = {'personId': member.id};
      w.shown.addAll({'debtor': member.name, 'qr': null});
      return _saveWaiting();
    }
    final id = _named(sale.id);
    await _enter(
      _write(
        WaitingKind.saleOnCredit,
        'POST',
        '/api/sales/$id/credit',
        {'personId': member.id},
        (_) => {
          'saleId': id,
          'sectionId': sale.sectionId,
          'number': sale.number,
          'debtor': member.name,
        },
      ),
    );
  }

  Future<void> cancelSale(Sale sale) async {
    if (_waitingThat(sale.id) case final w?) {
      _waiting.remove(w);
      return _saveWaiting();
    }
    final id = _named(sale.id);
    await _enter(
      _write(
        WaitingKind.saleCancelled,
        'DELETE',
        '/api/sales/$id',
        null,
        (_) => {
          'saleId': id,
          'sectionId': sale.sectionId,
          'number': sale.number,
          'over': sale.over,
        },
      ),
    );
  }

  /// The sales of [lines] become incomes of the section, one per activity: each line goes into the
  /// activity and the category (null for « Autre ») given for its id.
  Future<void> validateSales(
    int sectionId,
    Map<int, ({int activityId, int? categoryId})> lines,
  ) => _thenCount(
    _call(
      () => api.post('/api/sales/sections/$sectionId/validate', {
        'lines': [
          for (final MapEntry(key: id, value: (:activityId, :categoryId))
              in lines.entries)
            {'id': id, 'activityId': activityId, 'categoryId': categoryId},
        ],
      }),
    ),
  );

  /// The scout years, whether the member is of the unit staff, who reads the dues, and whether
  /// their account is linked to a member.
  Future<({List<ScoutYear> years, bool unitStaff, bool linked})>
  duesYears() async {
    final data = await _read('/api/dues') as Map;
    return (
      years: [
        for (final y in data['years'] as List)
          ScoutYear.fromJson(y as Map<String, dynamic>),
      ],
      unitStaff: data['unitStaff'] == true,
      linked: data['linked'] == true,
    );
  }

  Future<YearDues> dues(int yearId) async {
    final data = await _read('/api/dues/years/$yearId') as Map;
    final rates = data['rates'] as Map;
    final books = data['books'] as Map<String, dynamic>?;
    return (
      year: ScoutYear.fromJson(data['year'] as Map<String, dynamic>),
      rates: (
        one: rates['one'] as int,
        two: rates['two'] as int,
        three: rates['three'] as int,
        leader: rates['leader'] as int,
        route: rates['route'] as int,
        solidarity: rates['solidarity'] as int,
      ),
      ratesFrom: data['ratesFrom'] as int?,
      canEdit: data['canEdit'] == true,
      mail: data['mail'] == true,
      books: books == null ? null : Section.fromJson(books),
      activities: [
        for (final a in (data['activities'] as List).cast<Map>())
          (id: a['id'] as int, name: a['name'] as String),
      ],
      categories: [
        for (final c in data['categories'] as List)
          ComptaCategory.fromJson(c as Map<String, dynamic>),
      ],
      families: [
        for (final f in data['families'] as List)
          DuesFamily.fromJson(f as Map<String, dynamic>),
      ],
      solidarityPaid: data['solidarityPaid'] as int,
    );
  }

  Future<void> setDuesRates(int yearId, DuesRates rates) => _call(
    () => api.patch('/api/dues/years/$yearId/rates', {
      'one': rates.one,
      'two': rates.two,
      'three': rates.three,
      'leader': rates.leader,
      'route': rates.route,
      'solidarity': rates.solidarity,
    }),
  );

  Future<void> setDuesAmount(int yearId, int personId, int amount) => _call(
    () => api.patch('/api/dues/years/$yearId/members/$personId/amount', {
      'amount': amount,
    }),
  );

  Future<EmailTemplate> _template(String path) async {
    final data = await _read(path) as Map;
    EmailText read(Map j) =>
        (subject: j['subject'] as String, body: j['body'] as String);
    return (current: read(data), original: read(data['default'] as Map));
  }

  Future<void> _setTemplate(String path, EmailText text) => _call(
    () => api.patch(path, {'subject': text.subject, 'body': text.body}),
  );

  String _duesTemplatePath(DuesEmailKind kind, DuesReader reader) =>
      '/api/dues/templates/${kind.id}${reader.suffix}';

  Future<EmailTemplate> duesTemplate(DuesEmailKind kind, DuesReader reader) =>
      _template(_duesTemplatePath(kind, reader));

  Future<void> setDuesTemplate(
    DuesEmailKind kind,
    DuesReader reader,
    EmailText text,
  ) => _setTemplate(_duesTemplatePath(kind, reader), text);

  String _duesEmailPath(int yearId, int personId, DuesEmailKind kind) =>
      '/api/dues/years/$yearId/members/$personId/emails/${kind.id}';

  Future<DuesEmail> duesEmail(
    int yearId,
    int personId,
    DuesEmailKind kind,
  ) async {
    final data = await _read(_duesEmailPath(yearId, personId, kind)) as Map;
    return (
      to: (data['to'] as List).cast<String>(),
      subject: data['subject'] as String,
      text: data['text'] as String,
      qrs: [
        for (final q in (data['qrs'] as List).cast<Map>())
          (label: q['label'] as String, qr: q['qr'] as String),
      ],
    );
  }

  Future<void> sendDuesEmail(int yearId, int personId, DuesEmailKind kind) =>
      _call(() => api.post(_duesEmailPath(yearId, personId, kind)));

  /// [amount], in cents, received from the member [personId], named [of], in solidarity on [date].
  Future<void> addSolidarity(
    int yearId,
    int personId,
    DateTime date,
    int amount, {
    required String of,
  }) => _enter(
    _write(
      WaitingKind.solidarity,
      'POST',
      '/api/dues/years/$yearId/members/$personId/solidarity',
      {'date': isoDate(date), 'amount': amount},
      (n) => {
        'yearId': yearId,
        'personId': personId,
        'entryId': -n,
        'amount': amount,
        'paidOn': isoDate(date),
        'of': of,
      },
    ),
  );

  /// The dues of [personIds] become incomes of the unit staff's books in [activityId], dated today;
  /// [categoryId] null for « Autre ».
  Future<void> generateDues(
    int yearId, {
    required int activityId,
    required int? categoryId,
    required List<int> personIds,
  }) => _call(
    () => api.post('/api/dues/years/$yearId/generate', {
      'date': isoDate(DateTime.now()),
      'activityId': activityId,
      'categoryId': categoryId,
      'personIds': personIds,
    }),
  );

  Future<List<ScoutYear>> scoutYears() async {
    final data = await _read('/api/admin/years') as Map;
    return [
      for (final y in data['years'] as List)
        ScoutYear.fromJson(y as Map<String, dynamic>),
    ];
  }

  Future<void> createScoutYear(int startYear) =>
      _call(() => api.post('/api/admin/years', {'startYear': startYear}));

  Future<void> makeScoutYearCurrent(int id) =>
      _call(() => api.post('/api/admin/years/$id/current', {}));

  Future<void> deleteScoutYear(int id) =>
      _call(() => api.delete('/api/admin/years/$id'));

  Future<void> createSection(String name, Branch branch) => _call(
    () =>
        api.post('/api/admin/sections', {'name': name, 'branch': branch.name}),
  );

  Future<void> updateSection(int id, String name, Branch branch) => _call(
    () => api.patch('/api/admin/sections/$id', {
      'name': name,
      'branch': branch.name,
    }),
  );

  Future<void> deleteSection(int id) =>
      _call(() => api.delete('/api/admin/sections/$id'));

  Future<AttestationsModule> attestationsModule() async {
    final data = await _read('/api/attestations') as Map;
    return (
      unitStaff: data['unitStaff'] == true,
      linked: data['linked'] == true,
      mail: data['mail'] == true,
      driveLinked: data['driveLinked'] == true,
      years: (data['years'] as List).cast<int>(),
    );
  }

  Future<List<Attestation>> attestations(int year) async {
    final data = await _read('/api/attestations/years/$year') as Map;
    return [
      for (final a in data['attestations'] as List)
        Attestation.fromJson(a as Map<String, dynamic>),
    ];
  }

  /// The members of the unit, to choose whom an attestation goes to.
  Future<List<PersonSummary>> attestationPeople() =>
      _people('/api/attestations/people');

  /// One child's attestation, cut from the PDF of all of them, for its [year] of expenses.
  Future<void> importAttestation(AttestationPdf a, int year) => _call(
    () => api.post('/api/attestations', {
      'year': year,
      'number': a.number,
      'name': a.name,
      'lastName': a.lastName,
      'firstName': a.firstName,
      'birthDate': a.birthDate,
      'pdf': base64Encode(a.pdf),
    }, Api.uploadTimeout),
  );

  /// [personId] null: the member its name finds.
  Future<void> chooseAttestationMember(int id, int? personId) =>
      _call(() => api.patch('/api/attestations/$id', {'personId': personId}));

  /// Sends the attestation [id] to [emails] while Desk gives no address for it; none clears them.
  Future<void> typeAttestationEmails(int id, List<String> emails) =>
      _call(() => api.patch('/api/attestations/$id', {'emails': emails}));

  Future<Uint8List> attestationPdf(int id) async =>
      await _call(() => api.getBytes('/api/attestations/$id/pdf')) as Uint8List;

  Future<AttestationEmail> attestationEmail(int id) async {
    final data =
        await _call(() => api.get('/api/attestations/$id/email')) as Map;
    return (
      to: (data['to'] as List).cast<String>(),
      subject: data['subject'] as String,
      text: data['text'] as String,
      attachment: data['attachment'] as String,
    );
  }

  Future<void> sendAttestation(int id) =>
      _call(() => api.post('/api/attestations/$id/email'));

  Future<void> deleteAttestation(int id) =>
      _call(() => api.delete('/api/attestations/$id'));

  Future<void> deleteAttestations(int year) =>
      _call(() => api.delete('/api/attestations/years/$year'));

  Future<CuPage> cu() async {
    final data = await _read('/api/cu') as Map;
    return (
      reads: data['reads'] as bool,
      writes: data['writes'] as bool,
      linked: data['linked'] as bool,
      driveLinked: data['driveLinked'] as bool,
      calendarFailed: data['calendarFailed'] as bool,
      today: DateTime.parse(data['today'] as String),
      upcoming: _cus(data['upcoming']),
      years: (data['years'] as List).cast<int>(),
    );
  }

  List<Cu> _cus(dynamic list) => [
    for (final c in list as List) Cu.fromJson(c as Map<String, dynamic>),
  ];

  /// The councils over of the scout year starting in [startYear], the last one first.
  Future<List<Cu>> cuYear(int startYear) async =>
      _cus((await _read('/api/cu/years/$startYear') as Map)['cus']);

  Future<List<CuFound>> searchCu(String query) async {
    final data =
        await _call(
              () => api.get(
                '/api/cu/search?q=${Uri.encodeQueryComponent(query)}',
              ),
            )
            as Map;
    return [
      for (final f in (data['found'] as List).cast<Map<String, dynamic>>())
        (
          day: DateTime.parse(f['day'] as String),
          document: switch (f['document']) {
            final Map<String, dynamic> d => (
              id: d['id'] as int,
              title: d['title'] as String,
            ),
            _ => null,
          },
          agenda: f['agenda'] as List?,
          excerpt: [
            for (final part
                in (f['excerpt'] as List).cast<Map<String, dynamic>>())
              (text: part['text'] as String, found: part['found'] as bool),
          ],
        ),
    ];
  }

  /// Adds a council on [day], or with [from] changes the one of that day.
  Future<void> saveCu({
    DateTime? from,
    required DateTime day,
    required String? startsAt,
    required String? endsAt,
    required String place,
  }) {
    final body = {
      'day': isoDate(day),
      'startsAt': startsAt,
      'endsAt': endsAt,
      'place': place,
    };
    return _call(
      () => from == null
          ? api.post('/api/cu/meetings', body)
          : api.patch('/api/cu/meetings/${isoDate(from)}', body),
    );
  }

  Future<void> deleteCu(DateTime day) =>
      _call(() => api.delete('/api/cu/meetings/${isoDate(day)}'));

  Future<void> saveCuAgenda(
    DateTime day,
    List<dynamic>? agenda, {
    required bool published,
  }) => _call(
    () => api.patch('/api/cu/meetings/${isoDate(day)}/agenda', {
      'agenda': agenda,
      'published': published,
    }),
  );

  /// [text]: what the app read in the [pdf], for the search; null when it read nothing.
  Future<void> importCuDocument({
    required DateTime day,
    required String title,
    required String? text,
    required Uint8List pdf,
  }) => _call(
    () => api.post('/api/cu/documents', {
      'day': isoDate(day),
      'title': title,
      'text': text,
      'pdf': base64Encode(pdf),
    }, Api.uploadTimeout),
  );

  Future<void> updateCuDocument(int id, DateTime day, String title) => _call(
    () => api.patch('/api/cu/documents/$id', {
      'day': isoDate(day),
      'title': title,
    }),
  );

  Future<Uint8List> cuDocumentPdf(int id) async =>
      await _call(
            () => api.getBytes('/api/cu/documents/$id/pdf', Api.uploadTimeout),
          )
          as Uint8List;

  Future<void> deleteCuDocument(int id) =>
      _call(() => api.delete('/api/cu/documents/$id'));

  List<CampSection> _campSections(dynamic list) => [
    for (final s in (list as List).cast<Map<String, dynamic>>())
      (
        id: s['id'] as int,
        name: s['name'] as String,
        branch: Branch.values.byName(s['branch'] as String),
        led: s['led'] as bool,
      ),
  ];

  List<ScheduleActivity> _scheduleActivities(dynamic list) => [
    for (final a in list as List)
      ScheduleActivity.fromJson(a as Map<String, dynamic>),
  ];

  List<ScheduleCouncil> _scheduleCouncils(dynamic list) => [
    for (final c in (list as List).cast<Map<String, dynamic>>())
      (
        day: DateTime.parse(c['day'] as String),
        startsAt: c['startsAt'] as String?,
        endsAt: c['endsAt'] as String?,
        place: c['place'] as String?,
      ),
  ];

  /// The unit's schedule in the scout year that starts in [year], the one under way if null.
  Future<SchedulePage> schedule([int? year]) async {
    final data =
        await _read(year == null ? '/api/schedule' : '/api/schedule?year=$year')
            as Map;
    final agenda = data['agenda'] as Map;
    // A page kept on the device since before it was told has none.
    final beside = data['beside'] as Map?;
    return (
      writes: data['writes'] as bool,
      reads: data['reads'] == true,
      today: DateTime.parse(data['today'] as String),
      year: data['year'] as int,
      // A page kept on the device since before the drafts has none.
      drafts: data['drafts'] == true,
      years: (data['years'] as List).cast<int>(),
      sections: [
        for (final s in (data['sections'] as List).cast<Map<String, dynamic>>())
          (
            id: s['id'] as int,
            name: s['name'] as String,
            branch: Branch.values.byName(s['branch'] as String),
            usual: s['usual'] as bool,
            // A page kept on the device since before the schedule opened on its activities.
            led: s['led'] == true,
          ),
      ],
      templates: [
        for (final t
            in (data['templates'] as List).cast<Map<String, dynamic>>())
          (
            id: t['id'] as int,
            name: t['name'] as String,
            startsAt: t['startsAt'] as String,
            endsAt: t['endsAt'] as String,
          ),
      ],
      activities: _scheduleActivities(data['activities']),
      councils: _scheduleCouncils(data['councils']),
      beside: (
        activities: _scheduleActivities(beside?['activities'] ?? const []),
        councils: _scheduleCouncils(beside?['councils'] ?? const []),
      ),
      agenda: (
        linked: agenda['linked'] as bool,
        receives: agenda['receives'] as bool,
        due: agenda['due'] as int,
        // A page kept on the device since before it was told.
        failed: agenda['failed'] == true,
      ),
    );
  }

  /// Plans an activity on each of [periods], from a day to another; or with [id] changes that one,
  /// which is held on the first of them.
  Future<void> saveScheduleActivity({
    int? id,
    required ActivityKind kind,
    required List<(DateTime, DateTime)> periods,
    required String? startsAt,
    required String? endsAt,
    required String title,
    required List<int> sectionIds,
  }) {
    final body = {
      'kind': kind.name,
      'startsAt': startsAt,
      'endsAt': endsAt,
      'title': title,
      'sectionIds': sectionIds,
    };
    Map<String, String> days((DateTime, DateTime) period) => {
      'fromDay': isoDate(period.$1),
      'toDay': isoDate(period.$2),
    };
    return _call(
      () => id == null
          ? api.post('/api/schedule/activities', {
              ...body,
              'periods': [for (final period in periods) days(period)],
            })
          : api.patch('/api/schedule/activities/$id', {
              ...body,
              ...days(periods.first),
            }),
    );
  }

  Future<void> deleteScheduleActivity(int id) =>
      _call(() => api.delete('/api/schedule/activities/$id'));

  List<Explorer> _explorers(dynamic list) => [
    for (final e in (list as List).cast<Map<String, dynamic>>())
      (
        sectionId: e['sectionId'] as int,
        name: e['name'] as String,
        totem: e['totem'] as String?,
      ),
  ];

  List<CampLeader> _campLeaders(dynamic list) => [
    for (final l in (list as List).cast<Map<String, dynamic>>())
      (id: l['id'] as int, name: l['name'] as String),
  ];

  /// An activity of the schedule, with who explores its sections there and what they plan of it.
  Future<ScheduleActivityPage> scheduleActivity(int id) async {
    final data = await _read('/api/schedule/activities/$id') as Map;
    return (
      today: DateTime.parse(data['today'] as String),
      activity: ScheduleActivity.fromJson(
        data['activity'] as Map<String, dynamic>,
      ),
      sections: _campSections(data['sections']),
      explorers: _explorers(data['explorers']),
      plans: [
        for (final p in (data['plans'] as List).cast<Map<String, dynamic>>())
          (
            sectionId: p['sectionId'] as int,
            leaders: _campLeaders(p['leaders']),
            camp: switch (p['camp']) {
              final Map<String, dynamic> camp => _campPlanning(camp),
              _ => null,
            },
          ),
      ],
    );
  }

  /// The id of the camp the section [sectionId] has of the activity [activityId] of the schedule,
  /// made if it had none.
  Future<int> scheduledCamp(int activityId, int sectionId) async =>
      ((await _call(
                () => api.post('/api/schedule/activities/$activityId/camps', {
                  'sectionId': sectionId,
                }),
              ))
              as Map)['id']
          as int;

  /// Publishes the drafts of the scout year that starts in [year].
  Future<void> publishSchedule(int year) =>
      _call(() => api.post('/api/schedule/published', {'year': year}));

  /// A new meeting template with [id] null.
  Future<void> saveMeetingTemplate(
    int? id, {
    required String name,
    required String startsAt,
    required String endsAt,
  }) {
    final body = {'name': name, 'startsAt': startsAt, 'endsAt': endsAt};
    return _call(
      () => id == null
          ? api.post('/api/schedule/templates', body)
          : api.patch('/api/schedule/templates/$id', body),
    );
  }

  Future<void> deleteMeetingTemplate(int id) =>
      _call(() => api.delete('/api/schedule/templates/$id'));

  /// The camps of the scout year that starts in [year], the one under way if null.
  Future<CampsPage> camps([int? year]) async {
    final data =
        await _read(year == null ? '/api/camps' : '/api/camps?year=$year')
            as Map;
    final today = DateTime.parse(data['today'] as String);
    // A page kept on the device since before the camps were listed a year at a time has all of
    // them, and tells no year.
    final shown = data['year'] as int? ?? scoutYearOf(today);
    return (
      reads: data['reads'] as bool,
      decides: data['decides'] as bool,
      linked: data['linked'] as bool,
      today: today,
      year: shown,
      years: (data['years'] as List?)?.cast<int>() ?? [shown],
      sections: _campSections(data['sections']),
      camps: [
        for (final c in data['camps'] as List)
          Camp.fromJson(c as Map<String, dynamic>),
      ],
      planned: [
        // A page kept on the device since before the camps of the schedule has none.
        for (final p
            in ((data['planned'] as List?) ?? const [])
                .cast<Map<String, dynamic>>())
          (
            activityId: p['activityId'] as int,
            title: p['title'] as String,
            fromDay: DateTime.parse(p['fromDay'] as String),
            toDay: DateTime.parse(p['toDay'] as String),
            sectionIds: (p['sectionIds'] as List).cast<int>(),
          ),
      ],
    );
  }

  Future<CampPlanning> camp(int id) async =>
      _campPlanning(await _read('/api/camps/$id') as Map<String, dynamic>);

  CampPlanning _campPlanning(Map<String, dynamic> data) {
    return (
      camp: Camp.fromJson(data),
      decides: data['decides'] as bool,
      today: DateTime.parse(data['today'] as String),
      sections: _campSections(data['sections']),
      journeys: {
        for (final j in (data['journeys'] as List).cast<Map<String, dynamic>>())
          CampWay.values.byName(j['way'] as String): (
            mode: switch (j['mode']) {
              final String mode => CampJourneyMode.values.byName(mode),
              _ => null,
            },
            meetingPlace: j['meetingPlace'] as String?,
            meetsAt: j['meetsAt'] as String?,
            note: j['note'] as String?,
          ),
      },
      intentions: data['intentions'] as List?,
      leaders: _campLeaders(data['leaders']),
      // A camp kept on the device since before the camps of the schedule has neither.
      inCharge: _campLeaders(data['inCharge'] ?? const []),
      explorers: _explorers(data['explorers'] ?? const []),
      participants: _sectionMembers(data['participants']),
      dayTypes: [
        for (final t in (data['dayTypes'] as List).cast<Map<String, dynamic>>())
          (id: t['id'] as int, name: t['name'] as String),
      ],
      activities: [
        for (final a in data['activities'] as List)
          CampActivity.fromJson(a as Map<String, dynamic>),
      ],
    );
  }

  /// Makes a camp and gives its id, or with [id] changes that one: with [moveActivities], what is
  /// planned follows its first day.
  Future<int> saveCamp({
    int? id,
    required String name,
    required String place,
    required String address,
    required DateTime fromDay,
    required DateTime toDay,
    required List<int> sectionIds,
    bool moveActivities = false,
  }) async {
    final body = {
      'name': name,
      'place': place,
      'address': address,
      'fromDay': isoDate(fromDay),
      'toDay': isoDate(toDay),
      'sectionIds': sectionIds,
    };
    if (id == null) {
      return ((await _call(() => api.post('/api/camps', body))) as Map)['id']
          as int;
    }
    await _call(
      () => api.patch('/api/camps/$id', {
        ...body,
        'moveActivities': moveActivities,
      }),
    );
    return id;
  }

  /// Settles how the participants get to a camp or back; nothing given, it is to settle again.
  Future<void> saveCampJourney(
    int campId,
    CampWay way, {
    required CampJourneyMode? mode,
    required String meetingPlace,
    required String? meetsAt,
    required String note,
  }) => _call(
    () => api.patch('/api/camps/$campId/journeys/${way.name}', {
      'mode': mode?.name,
      'meetingPlace': meetingPlace,
      'meetsAt': meetsAt,
      'note': note,
    }),
  );

  /// Puts animateurs of a camp's sections in charge of it.
  Future<void> setCampLeaders(int campId, List<int> leaderIds) => _call(
    () => api.patch('/api/camps/$campId/leaders', {'leaderIds': leaderIds}),
  );

  /// What the organizers of a camp want for their scouts by its end; null for nothing yet.
  Future<void> saveCampIntentions(int campId, List<dynamic>? intentions) =>
      _call(
        () => api.patch('/api/camps/$campId/intentions', {
          'intentions': intentions,
        }),
      );

  List<SectionMember> _sectionMembers(dynamic list) => [
    for (final m in list as List)
      SectionMember.fromJson(m as Map<String, dynamic>),
  ];

  /// Those who may take part in a camp: all the members of the unit.
  Future<List<SectionMember>> campMembers(int campId) async => _sectionMembers(
    (await _call(() => api.get('/api/camps/$campId/members'))
        as Map)['members'],
  );

  Future<void> setCampParticipants(int campId, List<int> personIds) => _call(
    () =>
        api.patch('/api/camps/$campId/participants', {'personIds': personIds}),
  );

  /// Shows activities to the participants of a camp, or no longer.
  Future<void> publishCampActivities(
    int campId,
    List<int> activityIds, {
    required bool published,
  }) => _call(
    () => api.patch('/api/camps/$campId/published', {
      'activityIds': activityIds,
      'published': published,
    }),
  );

  Future<void> deleteCamp(int id) => _call(() => api.delete('/api/camps/$id'));

  /// Adds a day type to a camp and gives its id, or with [id] renames that one.
  Future<int> saveCampDayType(int campId, String name, {int? id}) async {
    if (id == null) {
      return ((await _call(
                () => api.post('/api/camps/$campId/day-types', {'name': name}),
              ))
              as Map)['id']
          as int;
    }
    await _call(
      () => api.patch('/api/camps/$campId/day-types/$id', {'name': name}),
    );
    return id;
  }

  Future<void> deleteCampDayType(int campId, int id) =>
      _call(() => api.delete('/api/camps/$campId/day-types/$id'));

  /// Copies a day type's activities onto [days], in place of theirs with [replace].
  Future<void> applyCampDayType(
    int campId,
    int id,
    List<DateTime> days, {
    required bool replace,
  }) => _call(
    () => api.post('/api/camps/$campId/day-types/$id/apply', {
      'days': days.map(isoDate).toList(),
      'replace': replace,
    }),
  );

  /// Plans an activity on [day] of a camp or in its day type [dayTypeId], or with [id] changes
  /// that one.
  Future<void> saveCampActivity(
    int campId, {
    int? id,
    required DateTime? day,
    required int? dayTypeId,
    required String title,
    required String startsAt,
    required String? endsAt,
    required String place,
    required List<dynamic>? description,
    required String material,
    required ScoutMethod? method,
    required ScoutAmbition? ambition,
    required List<ScoutValue> values,
    required List<int> leaderIds,
  }) {
    final body = {
      'day': day == null ? null : isoDate(day),
      'dayTypeId': dayTypeId,
      'title': title,
      'startsAt': startsAt,
      'endsAt': endsAt,
      'place': place,
      'description': description,
      'material': material,
      'method': method?.key,
      'ambition': ambition?.key,
      'values': [for (final v in values) v.key],
      'leaderIds': leaderIds,
    };
    return _call(
      () => id == null
          ? api.post('/api/camps/$campId/activities', body)
          : api.patch('/api/camps/$campId/activities/$id', body),
    );
  }

  Future<void> deleteCampActivity(int campId, int id) =>
      _call(() => api.delete('/api/camps/$campId/activities/$id'));

  Future<TrainingsPage> trainings() async {
    final data = await _read('/api/trainings') as Map;
    DateTime? day(dynamic v) => v == null ? null : DateTime.parse(v as String);
    TrainingTrack track(dynamic key) =>
        TrainingTrack.values.firstWhere((t) => t.key == key);
    return (
      reads: data['reads'] as bool,
      linked: data['linked'] as bool,
      today: DateTime.parse(data['today'] as String),
      me: data['me'] as int?,
      sections: [
        for (final s in (data['sections'] as List).cast<Map<String, dynamic>>())
          (
            id: s['id'] as int,
            name: s['name'] as String,
            track: track(s['track']),
            leaderIds: (s['leaderIds'] as List).cast<int>(),
            // A page the device kept before who leads each section has none.
            inChargeIds: (s['inChargeIds'] as List? ?? const []).cast<int>(),
            piDays: switch (s['piDays']) {
              final Map<String, dynamic> p => (
                notes: p['notes'] as bool,
                noted: [
                  for (final n
                      in (p['noted'] as List).cast<Map<String, dynamic>>())
                    (
                      id: n['id'] as int,
                      personId: n['personId'] as int,
                      name: n['name'] as String,
                      totem: n['totem'] as String?,
                      day: DateTime.parse(n['day'] as String),
                    ),
                ],
                pionniers: [
                  for (final n
                      in (p['pionniers'] as List).cast<Map<String, dynamic>>())
                    (
                      id: n['id'] as int,
                      name: n['name'] as String,
                      totem: n['totem'] as String?,
                    ),
                ],
              ),
              _ => null,
            },
          ),
      ],
      people: [
        for (final p in (data['people'] as List).cast<Map<String, dynamic>>())
          (
            id: p['id'] as int,
            name: p['name'] as String,
            totem: p['totem'] as String?,
            cubTotem: p['cubTotem'] as String?,
            canWrite: p['canWrite'] as bool,
            steps: [
              for (final s in p['steps'] as List)
                TrainingStep.fromJson(s as Map<String, dynamic>),
            ],
            paths: [
              for (final path
                  in (p['paths'] as List).cast<Map<String, dynamic>>())
                (
                  track: track(path['track']),
                  missing: [
                    for (final key in path['missing'] as List)
                      TrainingGap.values.firstWhere((g) => g.key == key),
                  ],
                  brevetBy: day(path['brevetBy']),
                  completedOn: day(path['completedOn']),
                ),
            ],
          ),
      ],
    );
  }

  /// Notes a step for the member [personId], or with [id] changes that one.
  Future<void> saveTrainingStep({
    int? id,
    required int personId,
    required TrainingKind kind,
    required DateTime day,
    required int? days,
    required String title,
  }) {
    final body = {
      'kind': kind.key,
      'day': isoDate(day),
      'days': days,
      'title': title,
    };
    return _call(
      () => id == null
          ? api.post('/api/trainings/people/$personId/steps', body)
          : api.patch('/api/trainings/steps/$id', body),
    );
  }

  Future<void> deleteTrainingStep(int id) =>
      _call(() => api.delete('/api/trainings/steps/$id'));

  Future<ExplosPage> explos() async {
    final data = await _read('/api/explos') as Map;
    List<Map<String, dynamic>> list(dynamic v) =>
        (v as List).cast<Map<String, dynamic>>();
    return (
      reads: data['reads'] as bool,
      linked: data['linked'] as bool,
      today: DateTime.parse(data['today'] as String),
      hosts: [
        for (final s in list(data['hosts']))
          (
            id: s['id'] as int,
            name: s['name'] as String,
            branch: Branch.values.byName(s['branch'] as String),
            led: s['led'] as bool,
          ),
      ],
      postes: [
        for (final s in list(data['postes']))
          (
            id: s['id'] as int,
            name: s['name'] as String,
            plans: s['plans'] as bool,
            pionniers: [
              for (final p in list(s['pionniers']))
                (
                  id: p['id'] as int,
                  name: p['name'] as String,
                  totem: p['totem'] as String?,
                  year: p['year'] as int?,
                  missingBranches: [
                    for (final branch in (p['missing'] as Map)['branches'])
                      Branch.values.byName(branch as String),
                  ],
                  missingSectionIds:
                      ((p['missing'] as Map)['sectionIds'] as List).cast<int>(),
                ),
            ],
          ),
      ],
      explos: [
        for (final e in list(data['explos']))
          (
            id: e['id'] as int,
            personId: e['personId'] as int,
            sectionId: e['sectionId'] as int,
            state: ExploState.values.byName(e['state'] as String),
            meetings: [
              for (final m in list(e['meetings']))
                (
                  activityId: m['activityId'] as int?,
                  fromDay: DateTime.parse(m['fromDay'] as String),
                  toDay: DateTime.parse(m['toDay'] as String),
                  startsAt: m['startsAt'] as String?,
                  endsAt: m['endsAt'] as String?,
                  title: m['title'] as String,
                ),
            ],
            canPlan: e['canPlan'] as bool,
            canEvaluate: e['canEvaluate'] as bool,
            evaluated: e['evaluated'] as bool,
            feedback: switch (e['feedback']) {
              final Map<String, dynamic> f => (
                text: f['text'] as String,
                by: f['by'] as String?,
                on: DateTime.parse(f['on'] as String),
              ),
              _ => null,
            },
          ),
      ],
      activities: [
        for (final a in list(data['activities']))
          (
            id: a['id'] as int,
            fromDay: DateTime.parse(a['fromDay'] as String),
            toDay: DateTime.parse(a['toDay'] as String),
            startsAt: a['startsAt'] as String?,
            endsAt: a['endsAt'] as String?,
            title: a['title'] as String,
            sectionIds: (a['sectionIds'] as List).cast<int>(),
          ),
      ],
    );
  }

  /// Who explores which section at an activity of the schedule, by pionnier, among those the member
  /// plans for: whoever is left out no longer goes.
  Future<void> placeExplos(int activityId, Map<int, int> sectionByPionnier) =>
      _call(
        () => api.patch('/api/explos/activities/$activityId', {
          'pionniers': [
            for (final MapEntry(key: personId, value: sectionId)
                in sectionByPionnier.entries)
              {'personId': personId, 'sectionId': sectionId},
          ],
        }),
      );

  Future<void> deleteExplo(int id) =>
      _call(() => api.delete('/api/explos/$id'));

  /// What a section writes of an explo; an empty [text] takes it away.
  Future<void> saveExploFeedback(int id, String text) =>
      _call(() => api.patch('/api/explos/$id/feedback', {'text': text}));

  /// What the server answers at [path], kept on the device; without a connection, what it
  /// answered last.
  Future<dynamic> _read(String path) async {
    final key = '$_pageKey$path';
    final kept = await _store.read(key);
    if (!_offline || kept == null) {
      try {
        final data = await _call(
          () => api.get(path, kept == null ? Api.timeout : _keptPageTimeout),
        );
        await _store.write(
          key,
          jsonEncode({
            'at': DateTime.now().millisecondsSinceEpoch,
            'data': data,
          }),
        );
        return _withWaiting(path, data);
      } on ApiException catch (e) {
        if (!e.isNetwork) {
          // A page the member may no longer read is not theirs to keep either.
          await _store.remove(key);
          rethrow;
        }
      }
    }
    if (kept == null) throw ApiException(0, 'page_not_kept');
    final page = jsonDecode(kept) as Map<String, dynamic>;
    final at = DateTime.fromMillisecondsSinceEpoch(page['at'] as int);
    if (_keptSince == null || at.isBefore(_keptSince!)) {
      _keptSince = at;
      notifyListeners();
    }
    return _withWaiting(path, page['data']);
  }

  /// [page] with what waits to be sent, as it will read once the server has received it.
  dynamic _withWaiting(String path, dynamic page) {
    if (page is Map<String, dynamic>) {
      for (final w in _waiting) {
        if (w.refused == null) showWaiting(w, path, page);
      }
    }
    return page;
  }

  String get _waitingStore => '$_waitingKey${user!.id}';

  String _fileStore(Waiting w) => '$_fileKey${user!.id}:${w.n}';

  Future<void> _loadWaiting() async {
    final kept = await _store.read(_waitingStore);
    if (kept == null) return;
    final j = jsonDecode(kept) as Map<String, dynamic>;
    _next = j['next'] as int;
    _made = {
      for (final MapEntry(:key, :value) in (j['made'] as Map).entries)
        int.parse(key as String): value as int,
    };
    _waiting = [
      for (final w in j['list'] as List)
        Waiting.fromJson(w as Map<String, dynamic>),
    ];
  }

  Future<void> _saveWaiting() async {
    await _store.write(
      _waitingStore,
      jsonEncode({
        'next': _next,
        'made': {for (final e in _made.entries) '${e.key}': e.value},
        'list': _waiting,
      }),
    );
    notifyListeners();
  }

  Waiting _write(
    WaitingKind kind,
    String method,
    String path,
    Map<String, dynamic>? body,
    Map<String, dynamic> Function(int n) shown,
  ) {
    final n = _next++;
    return Waiting(
      n: n,
      key: newWriteKey(_random),
      kind: kind,
      method: method,
      path: path,
      body: body,
      shown: shown(n),
    );
  }

  /// What was entered under [id] and still waits; null for what the server has.
  Waiting? _waitingThat(int id) =>
      id > 0 ? null : _waiting.where((w) => w.n == -id).firstOrNull;

  /// [id] as the server knows it: what was entered while waiting has been given its id since.
  int _named(int id) =>
      id > 0 ? id : _made[-id] ?? (throw ApiException(404, 'not_found'));

  /// [w] to the server, the ids of what waited before it in its body ([WaitingKind.receipt]: with
  /// its [file], kept on the device otherwise); [body] in its body's stead if given. [atOnce], as
  /// the member enters it, the server is not waited for as long as when it is sent later, behind
  /// the pages: the member goes on with what the device keeps.
  Future<dynamic> _send(
    Waiting w, {
    Map<String, dynamic>? body,
    String? file,
    bool atOnce = false,
  }) async {
    final sent = body ?? w.body;
    final named = sent == null ? null : {...sent};
    if (named != null) {
      for (final field in const ['receiptId', 'counterpartyId']) {
        if (named[field] case final int id when id < 0) {
          // What it stands on was refused, or given up.
          named[field] =
              _made[-id] ?? (throw ApiException(409, 'waiting_refused'));
        }
      }
      if (w.kind == WaitingKind.receipt) {
        named['file'] = file ?? await _store.read(_fileStore(w));
      }
    }
    return api.write(
      w.method,
      w.path,
      body: named,
      key: w.key,
      within: switch ((w.kind == WaitingKind.receipt, atOnce)) {
        (true, false) => Api.uploadTimeout,
        (false, true) => _keptPageTimeout,
        _ => Api.timeout,
      },
    );
  }

  /// Sends [w] at once when the server answers and nothing waits before it, with [now] in its
  /// body's stead if given; otherwise keeps it on the device, to send later. What the server
  /// answered, null for what is kept.
  Future<dynamic> _enter(
    Waiting w, {
    Map<String, dynamic>? now,
    String? file,
  }) async {
    if (!_offline && _waiting.every((x) => x.refused != null)) {
      try {
        return await _call(() => _send(w, body: now, file: file, atOnce: true));
      } on ApiException catch (e) {
        if (!e.isNetwork) rethrow;
      }
    }
    if (file != null) await _store.write(_fileStore(w), file);
    _waiting.add(w);
    await _saveWaiting();
    if (!_offline) unawaited(_sendWaiting());
    return null;
  }

  /// Sends what waits, in the order it was entered, until the server stops answering. What it
  /// refuses stays, with its answer, for the member to see. The pages shown are then read anew.
  Future<void> _sendWaiting() async {
    if (_sending) return;
    _sending = true;
    var sent = false;
    try {
      for (;;) {
        final next = _waiting.where((w) => w.refused == null).firstOrNull;
        if (next == null) break;
        final before = DateTime.now().millisecondsSinceEpoch;
        try {
          final answer = await _call(() => _send(next));
          await _sent(next, answer, before);
          sent = true;
        } on ApiException catch (e) {
          if (e.isNetwork || e.status == 401 || e.status >= 500) break;
          next.refused = {...e.data, 'status': e.status, 'error': e.code};
          await _saveWaiting();
        }
      }
    } finally {
      _sending = false;
      notifyListeners();
    }
    if (sent) _back.value++;
  }

  /// [w] has reached the server, which answered [answer]: the pages kept [before] then show it as
  /// the server has it, for the time they are read without a connection again.
  Future<void> _sent(Waiting w, dynamic answer, int before) async {
    _waiting.remove(w);
    if (w.makes) _made[w.n] = (answer as Map)['id'] as int;
    await _store.remove(_fileStore(w));
    await _saveWaiting();
    if (w.kind == WaitingKind.solidarity) {
      // The server answers with the year's dues.
      return _store.write(
        '$_pageKey/api/dues/years/${w.shown['yearId']}',
        jsonEncode({'at': before, 'data': answer}),
      );
    }
    final done = Waiting(
      n: w.n,
      key: w.key,
      kind: w.kind,
      method: w.method,
      path: w.path,
      body: switch (w.body) {
        {'receiptId': final int id} when id < 0 => {
          ...w.body!,
          'receiptId': _made[-id],
        },
        final body => body,
      },
      shown: w.makes ? answer as Map<String, dynamic> : w.shown,
    );
    for (final key in await _store.keys()) {
      if (!key.startsWith(_pageKey)) continue;
      final page =
          jsonDecode((await _store.read(key))!) as Map<String, dynamic>;
      final data = page['data'];
      if ((page['at'] as int) < before &&
          data is Map<String, dynamic> &&
          showWaiting(done, key.substring(_pageKey.length), data)) {
        await _store.write(key, jsonEncode(page));
      }
    }
  }

  /// Asks the server again, and sends it what waits.
  Future<void> sendWaiting() async {
    await reach();
    if (!_offline) await _sendWaiting();
  }

  /// Sends again what the server refused.
  Future<void> retryWaiting(Waiting w) async {
    w.refused = null;
    await _saveWaiting();
    await _sendWaiting();
  }

  /// Gives up what waits, never to be sent.
  Future<void> dropWaiting(Waiting w) async {
    _waiting.remove(w);
    await _store.remove(_fileStore(w));
    await _saveWaiting();
    _back.value++;
  }

  /// Asks the server whether it answers again.
  Future<void> reach() async {
    try {
      await refreshUser();
    } on ApiException {
      // Still without a connection, or the session has ended.
    }
  }

  void _reached(bool answered) {
    if (_offline == !answered) return;
    _offline = !answered;
    if (answered) _keptSince = null;
    notifyListeners();
    if (answered) {
      unawaited(_sendWaiting().then((_) => _back.value++));
      unawaited(checkVersion());
    }
  }

  /// A call that needs the session: one the server no longer knows signs out here.
  Future<dynamic> _call(Future<dynamic> Function() call) async {
    final token = api.token;
    try {
      final answer = await call();
      _reached(true);
      // Asked as someone else than whom the app now shows: neither to show nor to keep.
      if (api.token != token) throw ApiException(401, 'session_changed');
      return answer;
    } on ApiException catch (e) {
      _reached(!e.isNetwork);
      if (e.status == 401) await _endSession(token);
      rethrow;
    }
  }

  Future<void> _startSession(dynamic data) async {
    final map = data as Map;
    api.token = map['token'] as String;
    await _forgetAccount();
    await _prefs.setString(_tokenKey, api.token!);
    await _setUser(map);
    await _loadWaiting();
    _offline = false;
    _keptSince = null;
    _unread = 0;
    _toDo = 0;
    notifyListeners();
    unawaited(_sendWaiting());
  }

  Future<void> _setUser(Map data) async {
    user = User.fromJson(Map<String, dynamic>.from(data['user'] as Map));
    await _prefs.setString(_userKey, jsonEncode(user!.toJson()));
    notifyListeners();
  }

  /// Ends the session of [token], unless another has taken its place meanwhile: an administrator
  /// signed in as a member is back on their own account, anyone else is signed out.
  Future<void> _endSession(String? token) async {
    if (api.token != token) return;
    if (_ownSession case final own?) {
      _ownSession = null;
      await _startSession(own);
      await _prefs.remove(_ownSessionKey);
      _back.value++;
      // They may have lost their rights, or their session, since.
      return unawaited(reach());
    }
    api.token = null;
    user = null;
    await _prefs.remove(_tokenKey);
    await _prefs.remove(_userKey);
    await _forgetAccount();
    notifyListeners();
  }

  /// The pages and the images kept leave the device with the session.
  Future<void> _forgetAccount() async {
    for (final key in await _store.keys()) {
      if (key.startsWith(_pageKey) || key.startsWith(_imageKey)) {
        await _store.remove(key);
      }
    }
    _waiting = [];
    _made = {};
    _next = 1;
  }
}
