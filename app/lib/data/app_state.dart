import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/models.dart';
import '../core/shrink.dart';
import 'receipt_device.dart';
import 'api.dart';
import 'device_store.dart';
import 'drive_picker.dart';
import 'file_pick.dart';
import 'google_auth.dart';

typedef AuthStatus = ({
  bool needsSetup,
  bool setupCodeRequired,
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
    DeviceStore? store,
    http.Client? httpClient,
  }) : api = Api(baseUrl: serverUrl, client: httpClient),
       _givenStore = store;

  static Future<Uint8List?> _shrinkAside(Uint8List photo) =>
      compute(shrinkPhoto, photo);

  final String serverUrl;

  /// Null where Google sign-in is not configured (iOS, for now).
  final GoogleAuth? googleAuth;
  final FilePick filePick;

  /// A photo as it is stored ([shrinkPhoto]), null if it is not an image. Away from the screen's
  /// thread, where there is another; a test shrinks in place.
  final Future<Uint8List?> Function(Uint8List photo) shrink;

  /// Null where the device cannot read a receipt's photo.
  final ReadText? readText;

  /// Null where the device cannot draw a PDF receipt.
  final PdfPages? pdfPages;

  /// Null where Google's folder picker cannot open.
  final PickDriveFolder? pickDriveFolder;

  /// The device's scanner of documents, or the browser's camera; null where photos are chosen
  /// among its files.
  final TakePhotos? takePhotos;
  final Api api;
  late final SharedPreferences _prefs;

  /// A test's; the device's own otherwise.
  final DeviceStore? _givenStore;
  late final DeviceStore _store;

  User? user;
  bool get signedIn => user != null;

  /// The server did not answer the last call: the pages are read as the device kept them.
  bool get offline => _offline;
  var _offline = false;

  /// When the server gave the oldest of the pages read from the device since it stopped answering.
  DateTime? get keptSince => _keptSince;
  DateTime? _keptSince;

  /// Tells when the server answers again, for the pages shown to be read anew.
  Listenable get back => _back;
  final _back = ValueNotifier(0);

  static const _tokenKey = 'token';
  static const _userKey = 'user';
  static const _pageKey = 'page:';

  /// A page the device has kept is waited for this long, then read from the device.
  static const _keptPageTimeout = Duration(seconds: 6);

  @override
  void dispose() {
    _back.dispose();
    super.dispose();
  }

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    _store = _givenStore ?? await openDeviceStore();
    final token = _prefs.getString(_tokenKey);
    final saved = _prefs.getString(_userKey);
    if (token == null || saved == null) return;
    api.token = token;
    user = User.fromJson(jsonDecode(saved) as Map<String, dynamic>);
    try {
      await refreshUser();
    } on ApiException catch (e) {
      // Offline, the account last seen stays; a session the server no longer knows ends here.
      if (e.status == 401) await _endSession();
    }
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
      googleClientId: clientId is String && clientId.isNotEmpty
          ? clientId
          : null,
      googleApiKey: data['googleApiKey'] as String?,
    );
  }

  Future<void> login(String email, String password) async => _startSession(
    await api.post('/api/auth/login', {'email': email, 'password': password}),
  );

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

  Future<void> logout() async {
    try {
      await api.post('/api/auth/logout');
    } catch (_) {
      // Offline: the session stays unused on the server until it expires.
    }
    await _endSession();
  }

  Future<List<Member>> members() async {
    final data = await _read('/api/admin/users') as Map;
    return [
      for (final u in data['users'] as List)
        Member.fromJson(u as Map<String, dynamic>),
    ];
  }

  Future<List<PersonSummary>> people() => _people('/api/admin/people');

  /// For a treasurer to choose a counterparty among.
  Future<List<PersonSummary>> unitMembers() => _people('/api/compta/people');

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
  Future<({String code, DateTime expiresAt})> createInvite({
    int? personId,
  }) async {
    final data =
        await _call(
              () => api.post('/api/admin/invites', {'personId': ?personId}),
            )
            as Map;
    return (
      code: data['code'] as String,
      expiresAt: DateTime.fromMillisecondsSinceEpoch(data['expiresAt'] as int),
    );
  }

  Future<void> extendInvite(String code) =>
      _call(() => api.post('/api/admin/invites/$code/extend'));

  Future<void> deleteInvite(String code) =>
      _call(() => api.delete('/api/admin/invites/$code'));

  Future<Registry> registry() async {
    final data = await _read('/api/members') as Map;
    final last = data['lastDeskImport'] as Map<String, dynamic>?;
    return (
      sections: [
        for (final s in data['sections'] as List)
          Section.fromJson(s as Map<String, dynamic>),
      ],
      people: _inSections(data['people']),
      delegates: data['delegates'] as int?,
      canImport: data['canImport'] == true,
      linked: data['linked'] == true,
      lastDeskImport: last == null ? null : DeskImportDone.fromJson(last),
    );
  }

  Future<({Section section, List<Person> people})> sectionPeople(
    int sectionId,
  ) async {
    final data = await _read('/api/members/sections/$sectionId') as Map;
    return (
      section: Section.fromJson(data['section'] as Map<String, dynamic>),
      people: [
        for (final p in data['people'] as List)
          Person.fromJson(p as Map<String, dynamic>),
      ],
    );
  }

  /// The délégués and suppléants délégués, [Person.functions] their roles, with the sections they
  /// lead.
  Future<List<PersonInSections>> delegates() async {
    final data = await _read('/api/members/delegates') as Map;
    return _inSections(data['delegates']);
  }

  List<PersonInSections> _inSections(Object? people) => [
    for (final p in (people as List).cast<Map<String, dynamic>>())
      (
        person: Person.fromJson(p),
        sections: [for (final s in p['sections'] as List) s as String],
      ),
  ];

  /// What importing [file] would do; with [apply], done.
  Future<DeskImport> deskImport(Uint8List file, {required bool apply}) async =>
      DeskImport.fromJson(
        await _call(
              () => api.post('/api/members/desk-import', {
                'file': base64Encode(file),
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

  Future<void> deleteActivity(int id) =>
      _call(() => api.delete('/api/compta/activities/$id'));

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
      members: [
        for (final m in data['members'] as List)
          SectionMember.fromJson(m as Map<String, dynamic>),
      ],
      entries: [
        for (final e in data['entries'] as List)
          Entry.fromJson(e as Map<String, dynamic>),
      ],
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
    'repaidOn': f.repaidOn == null ? null : isoDate(f.repaidOn!),
    'bankAccountId': f.bankAccountId,
  };

  /// A new entry of the section; an expense entered from the receipt [receiptId] is linked to it.
  Future<void> addEntry(
    int sectionId,
    CategoryKind kind,
    EntryFields f, {
    int? receiptId,
  }) => _call(
    () => api.post('/api/compta/sections/$sectionId/entries', {
      'kind': kind.name,
      ..._entryBody(f),
      'receiptId': ?receiptId,
    }),
  );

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

  Future<void> updateEntry(int id, EntryFields f) =>
      _call(() => api.patch('/api/compta/entries/$id', _entryBody(f)));

  /// All an entry of a closed activity may still change.
  Future<void> updateRepaidOn(int id, DateTime? repaidOn) => _call(
    () => api.patch('/api/compta/entries/$id/repaid', {
      'repaidOn': repaidOn == null ? null : isoDate(repaidOn),
    }),
  );

  /// [personId] for one of the unit's members.
  Future<Counterparty> addCounterparty({
    required CategoryKind kind,
    int? personId,
    required String name,
    String? email,
    String? iban,
  }) async => Counterparty.fromJson(
    await _call(
          () => api.post('/api/compta/counterparties', {
            'kind': kind.name,
            'personId': personId,
            'name': name,
            'email': email,
            'iban': iban,
          }),
        )
        as Map<String, dynamic>,
  );

  Future<Counterparty> updateCounterparty(
    int id, {
    required String name,
    String? email,
    String? iban,
  }) async => Counterparty.fromJson(
    await _call(
          () => api.patch('/api/compta/counterparties/$id', {
            'name': name,
            'email': email,
            'iban': iban,
          }),
        )
        as Map<String, dynamic>,
  );

  Future<void> setDefaultBankAccount(int id) =>
      _call(() => api.post('/api/compta/bank-accounts/$id/default', {}));

  Future<void> deleteEntry(int id) =>
      _call(() => api.delete('/api/compta/entries/$id'));

  Map<String, dynamic> _transferBody(TransferFields f) => {
    'date': isoDate(f.date),
    'amount': f.amount,
    'fromAccountId': f.fromAccountId,
    'toAccountId': f.toAccountId,
    'description': f.description,
  };

  Future<void> addTransfer(int sectionId, TransferFields f) => _call(
    () =>
        api.post('/api/compta/sections/$sectionId/transfers', _transferBody(f)),
  );

  Future<void> updateTransfer(int id, TransferFields f) =>
      _call(() => api.patch('/api/compta/transfers/$id', _transferBody(f)));

  Future<void> deleteTransfer(int id) =>
      _call(() => api.delete('/api/compta/transfers/$id'));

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
  /// it waits for a treasurer to check it.
  Future<Receipt> addReceipt(
    int sectionId,
    Uint8List file, [
    ReceiptReading? reading,
  ]) async => Receipt.fromJson(
    await _call(
          () => api.post('/api/compta/sections/$sectionId/receipts', {
            'file': base64Encode(file),
            ..._receiptBody(
              reading == null
                  ? (name: null, date: null, amount: null)
                  : reading.fields,
            ),
            'toReview': reading != null,
            'otherAmounts': reading == null
                ? const <int>[]
                : reading.otherAmounts,
          }, Api.uploadTimeout),
        )
        as Map<String, dynamic>,
  );

  Future<void> updateReceipt(int id, ReceiptFields fields) =>
      _call(() => api.patch('/api/compta/receipts/$id', _receiptBody(fields)));

  /// The receipt once linked to the expense [entryId] of its section.
  Future<Receipt> linkReceipt(int id, int entryId) async => Receipt.fromJson(
    await _call(
          () => api.post('/api/compta/receipts/$id/entries', {
            'entryId': entryId,
          }),
        )
        as Map<String, dynamic>,
  );

  Future<Receipt> unlinkReceipt(int id, int entryId) async => Receipt.fromJson(
    await _call(() => api.delete('/api/compta/receipts/$id/entries/$entryId'))
        as Map<String, dynamic>,
  );

  Future<void> deleteReceipt(int id) =>
      _call(() => api.delete('/api/compta/receipts/$id'));

  /// The receipt's photo, or its PDF.
  Future<Uint8List> receiptFile(int id) async =>
      await _call(() => api.getBytes('/api/compta/receipts/$id/file'))
          as Uint8List;

  DriveLink? _driveLink(dynamic data) {
    final drive = (data as Map)['drive'] as Map<String, dynamic>?;
    return drive == null ? null : DriveLink.fromJson(drive);
  }

  /// The Google Drive linked for the receipts, null when none is.
  Future<DriveLink?> drive() async =>
      _driveLink(await _read('/api/admin/drive'));

  /// Links the Drive of the account picked in Google's window; null if cancelled.
  Future<DriveLink?> linkDrive(String clientId) async {
    final google = googleAuth!;
    await google.initialize(clientId);
    final code = await google.driveCode();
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

  /// [activityId] null for none, [categoryId] null for « Autre ».
  Future<void> addArticle(
    int sectionId,
    String name,
    int price,
    int? activityId,
    int? categoryId,
  ) => _call(
    () => api.post('/api/sales/sections/$sectionId/articles', {
      'name': name,
      'price': price,
      'activityId': activityId,
      'categoryId': categoryId,
    }),
  );

  Future<void> updateArticle(
    int id,
    String name,
    int price,
    int? activityId,
    int? categoryId,
  ) => _call(
    () => api.patch('/api/sales/articles/$id', {
      'name': name,
      'price': price,
      'activityId': activityId,
      'categoryId': categoryId,
    }),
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

  /// A sale of [quantities], by article id, made today: it waits to be paid.
  Future<Sale> sell(int sectionId, Map<int, int> quantities) async =>
      Sale.fromJson(
        await _call(
              () => api.post('/api/sales/sections/$sectionId/sales', {
                'date': isoDate(DateTime.now()),
                'lines': [
                  for (final MapEntry(key: id, value: quantity)
                      in quantities.entries)
                    {'articleId': id, 'quantity': quantity},
                ],
              }),
            )
            as Map<String, dynamic>,
      );

  /// Paid by a transfer to the account of its QR code, or in [cash].
  Future<void> salePaid(int id, {required bool cash}) =>
      _call(() => api.post('/api/sales/$id/paid', {'cash': cash}));

  Future<void> cancelSale(int id) => _call(() => api.delete('/api/sales/$id'));

  /// The sales of [lines] become incomes of the section, one per activity: each line goes into the
  /// activity and the category (null for « Autre ») given for its id.
  Future<void> validateSales(
    int sectionId,
    Map<int, ({int activityId, int? categoryId})> lines,
  ) => _call(
    () => api.post('/api/sales/sections/$sectionId/validate', {
      'lines': [
        for (final MapEntry(key: id, value: (:activityId, :categoryId))
            in lines.entries)
          {'id': id, 'activityId': activityId, 'categoryId': categoryId},
      ],
    }),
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

  Future<DuesTemplate> duesTemplate(DuesEmailKind kind) async {
    final data = await _read('/api/dues/templates/${kind.id}') as Map;
    DuesText read(Map j) =>
        (subject: j['subject'] as String, body: j['body'] as String);
    return (current: read(data), original: read(data['default'] as Map));
  }

  Future<void> setDuesTemplate(DuesEmailKind kind, DuesText text) => _call(
    () => api.patch('/api/dues/templates/${kind.id}', {
      'subject': text.subject,
      'body': text.body,
    }),
  );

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

  /// [amount], in cents, received from the member in solidarity on [date].
  Future<void> addSolidarity(
    int yearId,
    int personId,
    DateTime date,
    int amount,
  ) => _call(
    () => api.post('/api/dues/years/$yearId/members/$personId/solidarity', {
      'date': isoDate(date),
      'amount': amount,
    }),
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
        return data;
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
    return page['data'];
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
    if (answered) _back.value++;
  }

  /// A call that needs the session: one the server no longer knows signs out here.
  Future<dynamic> _call(Future<dynamic> Function() call) async {
    try {
      final answer = await call();
      _reached(true);
      return answer;
    } on ApiException catch (e) {
      _reached(!e.isNetwork);
      if (e.status == 401 && signedIn) await _endSession();
      rethrow;
    }
  }

  Future<void> _startSession(dynamic data) async {
    final map = data as Map;
    api.token = map['token'] as String;
    _reached(true);
    await _prefs.setString(_tokenKey, api.token!);
    await _setUser(map);
  }

  Future<void> _setUser(Map data) async {
    user = User.fromJson(Map<String, dynamic>.from(data['user'] as Map));
    await _prefs.setString(_userKey, jsonEncode(user!.toJson()));
    notifyListeners();
  }

  /// The pages kept leave the device with the session.
  Future<void> _endSession() async {
    api.token = null;
    user = null;
    await _prefs.remove(_tokenKey);
    await _prefs.remove(_userKey);
    for (final key in await _store.keys()) {
      if (key.startsWith(_pageKey)) await _store.remove(key);
    }
    notifyListeners();
  }
}
