import 'dart:typed_data';

import 'search.dart';

class User {
  const User({
    required this.id,
    required this.email,
    required this.name,
    required this.isAdmin,
    required this.unitStaff,
    this.branch,
    this.totem,
    this.birthday,
    required this.campDays,
    required this.passageDays,
    required this.arcEnCielDays,
    required this.hasPassword,
    this.googleEmail,
  });

  factory User.fromJson(Map<String, dynamic> j) => User(
    id: j['id'] as int,
    email: j['email'] as String,
    name: j['name'] as String,
    isAdmin: j['isAdmin'] == true,
    unitStaff: j['unitStaff'] == true,
    branch: switch (j['branch']) {
      final String name => Branch.values.byName(name),
      _ => null,
    },
    totem: j['totem'] as String?,
    birthday: j['birthday'] as String?,
    // An account kept on the device from before the server told them has none.
    campDays: [...?(j['campDays'] as List?)?.cast<String>()],
    passageDays: [...?(j['passageDays'] as List?)?.cast<String>()],
    arcEnCielDays: [...?(j['arcEnCielDays'] as List?)?.cast<String>()],
    hasPassword: j['hasPassword'] == true,
    googleEmail: j['googleEmail'] as String?,
  );

  final int id;
  final String email;
  final String name;
  final bool isAdmin;

  /// Told of the account signed in only: false for every account the administration lists.
  final bool unitStaff;

  /// Of the oldest age among the sections of the member the account is linked to; null without
  /// one, and, as [unitStaff], for every account the administration lists.
  final Branch? branch;

  /// Desk's, of the member the account is linked to; never their louveteau totem.
  final String? totem;

  /// The month and the day (MM-DD) the member the account is linked to was born; as [unitStaff],
  /// null for every account the administration lists.
  final String? birthday;

  /// The first day (YYYY-MM-DD) of each camp to come of the sections the member the account is
  /// linked to is in.
  final List<String> campDays;

  /// The first day (YYYY-MM-DD) of each activity to come the schedule names the passages.
  final List<String> passageDays;

  /// The days (YYYY-MM-DD) to come of the weekend of the Opération Arc-en-Ciel.
  final List<String> arcEnCielDays;
  final bool hasPassword;

  /// The Google account linked to this one, null when none is.
  final String? googleEmail;

  /// False for the account an administrator made ahead for a member, until their invite hands it over.
  bool get signsIn => hasPassword || googleEmail != null;

  Map<String, dynamic> toJson() => {
    'id': id,
    'email': email,
    'name': name,
    'isAdmin': isAdmin,
    'unitStaff': unitStaff,
    'branch': branch?.name,
    'totem': totem,
    'birthday': birthday,
    'campDays': campDays,
    'passageDays': passageDays,
    'arcEnCielDays': arcEnCielDays,
    'hasPassword': hasPassword,
    'googleEmail': googleEmail,
  };
}

/// A member as the administration lists them.
class Member {
  const Member({
    required this.user,
    required this.createdAt,
    this.personId,
    this.personName,
    this.totem,
    this.cubTotem,
    required this.sections,
    required this.active,
  });

  factory Member.fromJson(Map<String, dynamic> j) => Member(
    user: User.fromJson(j),
    createdAt: DateTime.fromMillisecondsSinceEpoch(j['createdAt'] as int),
    personId: j['personId'] as int?,
    personName: j['personName'] as String?,
    totem: j['totem'] as String?,
    cubTotem: j['cubTotem'] as String?,
    sections: [for (final s in j['sections'] as List) s as String],
    active: j['active'] as bool,
  );

  final User user;
  final DateTime createdAt;

  /// The member from Desk this account is linked to.
  final int? personId;
  final String? personName;
  final String? totem;
  final String? cubTotem;
  final List<String> sections;

  /// An animateur, in the Route or of the unit staff, as Desk last listed them.
  final bool active;
}

/// Every account, and when the unit's members were last imported from Desk: never when null.
typedef Accounts = ({List<Member> members, DateTime? deskImportedAt});

/// Whether a member signs in to their account [user], as the server tells it of them: not without
/// one, nor to the one an administrator made ahead for them.
bool accountSignsIn(Map<String, dynamic>? user) =>
    // A page kept on the device from before the server told it: every account was signed in to.
    user != null && user['signsIn'] != false;

/// A member of the unit as the list to link an account from shows them.
class PersonSummary {
  const PersonSummary({
    required this.id,
    required this.name,
    this.email,
    this.totem,
    this.cubTotem,
    required this.sections,
    required this.leader,
    required this.invited,
    this.userId,
    required this.signsIn,
  });

  factory PersonSummary.fromJson(Map<String, dynamic> j) => PersonSummary(
    id: j['id'] as int,
    name: '${j['firstName']} ${j['lastName']}',
    email: j['email'] as String?,
    totem: j['totem'] as String?,
    cubTotem: j['cubTotem'] as String?,
    sections: [for (final s in j['sections'] as List) s as String],
    // A page of the Ventes says neither: its animateurs choose a member, and invite no one.
    leader: j['leader'] == true,
    invited: j['invited'] == true,
    userId: (j['user'] as Map<String, dynamic>?)?['id'] as int?,
    signsIn: accountSignsIn(j['user'] as Map<String, dynamic>?),
  );

  final int id;
  final String name;
  final String? email;
  final String? totem;
  final String? cubTotem;
  final List<String> sections;
  final bool leader;

  /// Holds a code still valid.
  final bool invited;
  final int? userId;

  /// See [accountSignsIn].
  final bool signsIn;
}

class Invite {
  const Invite({
    required this.code,
    required this.expiresAt,
    this.personName,
    this.emailedAt,
    required this.sendable,
  });

  factory Invite.fromJson(Map<String, dynamic> j) => Invite(
    code: j['code'] as String,
    expiresAt: DateTime.fromMillisecondsSinceEpoch(j['expiresAt'] as int),
    personName: j['personName'] as String?,
    emailedAt: j['emailedAt'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(j['emailedAt'] as int),
    sendable: j['sendable'] == true,
  );

  final String code;
  final DateTime expiresAt;

  /// The member from Desk it was made for.
  final String? personName;

  /// When its e-mail last left; null too for one sent before the server kept it.
  final DateTime? emailedAt;

  /// Made for someone the server can write to.
  final bool sendable;

  bool expiredAt(DateTime now) => expiresAt.isBefore(now);

  String get spaced => spacedCode(code);
}

/// An invite code as it is read aloud or written down: two groups of five.
String spacedCode(String code) =>
    code.length == 10 ? '${code.substring(0, 5)} ${code.substring(5)}' : code;

/// The four logos of the youth branches come from Les Scouts' unit template
/// (github.com/lesscouts/template-unite, images/logos); the route, the Iama and the unit staff take
/// the app's own, as do the délégués, who are no section.
enum Branch {
  baladins('Baladins', 'assets/logos/baladins.png'),
  louveteaux('Louveteaux', 'assets/logos/louveteaux.png'),
  eclaireurs('Éclaireurs', 'assets/logos/eclaireurs.png'),
  pionniers('Pionniers', 'assets/logos/pionniers.png'),
  route('Route', 'assets/logos/unite.png'),
  iama('Iama', 'assets/logos/unite.png'),
  staff('Staff d’unité', 'assets/logos/unite.png');

  const Branch(this.label, this.logo);

  final String label;
  final String logo;

  /// What its animés are in, by their name for one; null for a branch without groups that last.
  String? get patrol => switch (this) {
    louveteaux => 'Sizaine',
    eclaireurs => 'Patrouille',
    _ => null,
  };

  /// What an animé who leads one of these is, short enough to stand beside a name.
  String? get patrolLeader => switch (this) {
    louveteaux => 'Sizenier',
    eclaireurs => 'CP',
    _ => null,
  };
}

/// [members] by the sizaine or patrouille [patrolOf] gives them, by name, those in none last.
List<(String?, List<T>)> byPatrol<T>(
  List<T> members,
  String? Function(T) patrolOf,
) {
  final names = {for (final m in members) ?patrolOf(m)}.toList()
    ..sort((a, b) => plain(a).compareTo(plain(b)));
  return [
    for (final name in [...names, null])
      if ([
            for (final m in members)
              if (patrolOf(m) == name) m,
          ]
          case final inIt when inIt.isNotEmpty)
        (name, inIt),
  ];
}

class Section {
  const Section({
    required this.id,
    required this.name,
    required this.branch,
    this.members,
    this.deskCode,
    this.deskName,
  });

  factory Section.fromJson(Map<String, dynamic> j) => Section(
    id: j['id'] as int,
    name: j['name'] as String,
    branch: Branch.values.byName(j['branch'] as String),
    members: j['members'] as int?,
    deskCode: j['deskCode'] as String?,
    deskName: j['deskName'] as String?,
  );

  final int id;

  /// The administrators' name for it; Desk's is [deskName].
  final String name;
  final Branch branch;

  /// Desk's code for it, by which each import finds it; null for a section Desk does not know.
  final String? deskCode;

  /// As Desk names it, read again at each import; null for the unit staff, which Desk lists
  /// without a section.
  final String? deskName;

  /// How many members Desk lists in it; null where the server does not count them.
  final int? members;
}

/// A member with the names of the sections they are in.
typedef PersonInSections = ({Person person, List<String> sections});

/// The year an animé is in, in their section, of how many ([of]), and the one their birth date gives
/// ([byBirth]), another when it was changed in the app; each null when it is not known.
typedef SectionYear = ({int? year, int? byBirth, int of});

/// Null for an animateur, and in a branch without a set number of years.
SectionYear? sectionYearFrom(dynamic json) => switch (json) {
  {
    'year': final int? year,
    'byBirth': final int? byBirth,
    'of': final int of,
  } =>
    (year: year, byBirth: byBirth, of: of),
  _ => null,
};

/// « 1re », « 2e ».
String ordinal(int n) => n == 1 ? '1re' : '${n}e';

/// What a member is in one of their sections, with their sizaine or their patrouille ([patrol]),
/// which they may lead; [treasurer]: they keep its books.
typedef Membership = ({
  int sectionId,
  String name,
  Branch branch,
  List<String> functions,
  String? patrol,
  bool leadsPatrol,
  SectionYear? sectionYear,
  bool treasurer,
});

/// A member as the registry gives them, with what they are in each of their sections.
typedef RegisteredPerson = ({
  Person person,
  List<String> sections,
  List<Membership> memberships,
});

/// What a member reads of the unit's registry in a scout [year], among [years]; null before the first
/// is made: their [sections] and the [people] in them, to
/// search among, [Person.functions] those they hold in any section; how many délégués it counts
/// (null unless they read every section), whether they may import Desk's file, and whether their
/// account is [linked] to a member.
typedef Registry = ({
  ScoutYear? year,
  List<ScoutYear> years,
  List<Section> sections,
  List<RegisteredPerson> people,
  int? delegates,
  bool canImport,
  bool linked,
  DeskImportDone? lastDeskImport,
});

/// A member of the unit, as Desk lists them; some have an account ([user]).
/// One of the contacts Desk lists for a member beside the member themself.
class Contact {
  const Contact({
    required this.kind,
    this.name,
    this.email,
    this.phone,
    this.mobile,
  });

  factory Contact.fromJson(Map<String, dynamic> j) {
    final name = [j['firstName'], j['lastName']].whereType<String>().join(' ');
    return Contact(
      kind: j['kind'] as String,
      name: name.isEmpty ? null : name,
      email: j['email'] as String?,
      phone: j['phone'] as String?,
      mobile: j['mobile'] as String?,
    );
  }

  /// Desk's word for them: « Père », « Mère », « Autre ».
  final String kind;
  final String? name;
  final String? email;
  final String? phone;
  final String? mobile;

  /// « Père : Shere Jungle », « Autre contact : Bagheera Panthère ».
  String get title =>
      [kind == 'Autre' ? 'Autre contact' : kind, ?name].join(' : ');
}

class Person {
  const Person({
    required this.id,
    required this.firstName,
    required this.lastName,
    this.birthDate,
    this.email,
    this.phone,
    this.mobile,
    this.address,
    this.contacts = const [],
    this.family = const [],
    this.totem,
    this.cubTotem,
    this.userId,
    this.userName,
    required this.signsIn,
    this.functions = const [],
    this.patrol,
    this.leadsPatrol = false,
    this.sectionYear,
    this.treasurer = false,
  });

  factory Person.fromJson(Map<String, dynamic> j) {
    final address = j['address'] as Map<String, dynamic>?;
    final user = j['user'] as Map<String, dynamic>?;
    final birth = j['birthDate'] as String?;
    return Person(
      id: j['id'] as int,
      firstName: j['firstName'] as String,
      lastName: j['lastName'] as String,
      birthDate: birth == null ? null : DateTime.parse(birth),
      email: j['email'] as String?,
      phone: j['phone'] as String?,
      mobile: j['mobile'] as String?,
      address: address == null
          ? null
          : [
              [
                address['street'],
                address['number'],
                if (address['box'] != null) 'bte ${address['box']}',
              ].whereType<String>().join(' '),
              [
                address['postalCode'],
                address['city'],
              ].whereType<String>().join(' '),
            ].where((l) => l.isNotEmpty).join(', '),
      contacts: [
        for (final c in j['contacts'] as List)
          Contact.fromJson(c as Map<String, dynamic>),
      ],
      family: [
        for (final f in (j['family'] as List).cast<Map<String, dynamic>>())
          (
            id: f['id'] as int,
            name: '${f['firstName']} ${f['lastName']}',
            totem: f['totem'] as String?,
            cubTotem: f['cubTotem'] as String?,
            sections: [for (final s in f['sections'] as List) s as String],
          ),
      ],
      totem: j['totem'] as String?,
      cubTotem: switch (j['cubTotem']) {
        {'name': final String? name, 'fixed': final bool fixed} => (
          name: name,
          fixed: fixed,
        ),
        _ => null,
      },
      userId: user?['id'] as int?,
      userName: user?['name'] as String?,
      signsIn: accountSignsIn(user),
      functions: [for (final f in j['functions'] as List) f as String],
      patrol: j['patrol'] as String?,
      leadsPatrol: j['leadsPatrol'] == true,
      sectionYear: sectionYearFrom(j['sectionYear']),
      treasurer: j['treasurer'] == true,
    );
  }

  final int id;
  final String firstName;
  final String lastName;
  final DateTime? birthDate;
  final String? email;
  final String? phone;
  final String? mobile;

  /// On one line: « Rue des Loups 7, 1080 Molenbeek-Saint-Jean ».
  final String? address;
  final List<Contact> contacts;

  /// The other members of their family: those who share an e-mail address, a phone number or an
  /// address with them, in Desk.
  final List<
    ({
      int id,
      String name,
      String? totem,
      String? cubTotem,
      List<String> sections,
    })
  >
  family;
  final String? totem;

  /// In a meute's staff: Akela for the animateur responsable, fixed; the others' entered here,
  /// null until then.
  final CubTotem? cubTotem;
  final int? userId;
  final String? userName;

  /// See [accountSignsIn].
  final bool signsIn;

  /// In the section listed.
  final List<String> functions;

  /// Their sizaine or their patrouille in the section listed.
  final String? patrol;

  /// They are its sizenier or its chef de patrouille, alone or with others.
  final bool leadsPatrol;

  /// In the section listed.
  final SectionYear? sectionYear;

  /// Keeps the books of the section listed.
  final bool treasurer;

  String get name => '$firstName $lastName';

  String? get shownTotem => totemShown(totem, cubTotem?.name);
}

typedef CubTotem = ({String? name, bool fixed});

/// The totem shown beside a member's name: in a meute's staff their louveteau totem, once it is
/// known, else Desk's.
String? totemShown(String? totem, String? cubTotem) => cubTotem ?? totem;

/// Both, where a search finds a meute's animateur by either.
String? bothTotems(String? totem, String? cubTotem) {
  final both = [?totem, ?cubTotem];
  return both.isEmpty ? null : both.join(' · ');
}

/// The Google Drive an administrator linked, where the receipts and the attestations go.
class DriveLink {
  const DriveLink({
    required this.email,
    required this.folderId,
    required this.folderName,
    required this.linkedAt,
    required this.backsUp,
    required this.backedUpAt,
    required this.accessLost,
  });

  factory DriveLink.fromJson(Map<String, dynamic> j) {
    final backup = j['backup'] as Map<String, dynamic>?;
    final at = backup?['at'] as int?;
    return DriveLink(
      email: j['email'] as String,
      folderId: j['folderId'] as String,
      folderName: j['folderName'] as String,
      linkedAt: DateTime.fromMillisecondsSinceEpoch(j['linkedAt'] as int),
      backsUp: backup != null,
      backedUpAt: at == null ? null : DateTime.fromMillisecondsSinceEpoch(at),
      accessLost: j['accessLost'] == true,
    );
  }

  /// Of the Google account whose Drive it is.
  final String email;

  /// The folder the receipts go in: the app's own, or one an administrator chose.
  final String folderId;
  final String folderName;
  final DateTime linkedAt;

  /// Whether the server copies its database to this Drive every day.
  final bool backsUp;

  /// Null before the first copy.
  final DateTime? backedUpAt;

  /// Whether Google refuses the account's access.
  final bool accessLost;

  String get folderUrl => 'https://drive.google.com/drive/folders/$folderId';
}

/// Where the server sends its e-mails.
class MailSetup {
  const MailSetup({
    required this.host,
    required this.port,
    required this.user,
    required this.from,
    required this.onlyTo,
  });

  factory MailSetup.fromJson(Map<String, dynamic> j) => MailSetup(
    host: j['host'] as String,
    port: j['port'] as int,
    user: j['user'] as String?,
    from: j['from'] as String,
    onlyTo: (j['onlyTo'] as List).cast<String>(),
  );

  /// Of its SMTP server.
  final String host;
  final int port;

  /// Whom it signs in as there, null when it does not.
  final String? user;

  /// In whose name the e-mails leave: « `99e Admin <compta@example.be>` ».
  final String from;

  /// The only ones who may receive an e-mail, each an address or the « @domain » of several;
  /// empty when anyone may.
  final List<String> onlyTo;
}

/// An e-mail the server was asked to send.
class SentEmail {
  const SentEmail({
    required this.to,
    required this.subject,
    required this.sentBy,
    required this.sentAt,
    required this.error,
  });

  factory SentEmail.fromJson(Map<String, dynamic> j) => SentEmail(
    to: (j['to'] as List).cast<String>(),
    subject: j['subject'] as String,
    sentBy: j['sentBy'] as String?,
    sentAt: DateTime.fromMillisecondsSinceEpoch(j['sentAt'] as int),
    error: j['error'] as String?,
  );

  final List<String> to;
  final String subject;

  /// The name of the account that asked for it, null once that account is deleted.
  final String? sentBy;
  final DateTime sentAt;

  /// What the SMTP server answered instead of taking it; null when it left.
  final String? error;
}

/// What is known of a receipt, each null until entered: the name of the place, the date, the
/// amount in cents.
typedef ReceiptFields = ({String? name, DateTime? date, int? amount});

/// An expense a receipt proves.
typedef ReceiptExpense = ({
  int id,
  DateTime date,
  int amount,
  String description,
});

/// What a device read on a receipt's photo: what it says, and the other amounts it may be of, the
/// likeliest first.
typedef ReceiptReading = ({ReceiptFields fields, List<int> otherAmounts});

/// A section's receipt, its photo in the linked Drive.
class Receipt {
  const Receipt({
    required this.id,
    required this.fields,
    required this.pdf,
    required this.toReview,
    required this.otherAmounts,
    required this.expenses,
    this.waiting = false,
  });

  factory Receipt.fromJson(Map<String, dynamic> j) => Receipt(
    id: j['id'] as int,
    fields: (
      name: j['name'] as String?,
      date: j['date'] == null ? null : DateTime.parse(j['date'] as String),
      amount: j['amount'] as int?,
    ),
    pdf: j['mediaType'] == 'application/pdf',
    toReview: j['toReview'] as bool,
    otherAmounts: (j['otherAmounts'] as List).cast<int>(),
    expenses: [
      for (final e in (j['entries'] as List).cast<Map<String, dynamic>>())
        (
          id: e['id'] as int,
          date: DateTime.parse(e['date'] as String),
          amount: e['amount'] as int,
          description: e['description'] as String,
        ),
    ],
    waiting: j['waiting'] == true,
  );

  final int id;
  final ReceiptFields fields;

  /// Kept on the device with its photo, for the server has not received it yet.
  final bool waiting;

  /// An invoice kept as the PDF it came as, not a photo.
  final bool pdf;

  /// Its fields are what a device read on its photo, with [otherAmounts], until a treasurer saves
  /// them.
  final bool toReview;
  final List<int> otherAmounts;

  /// The expenses of its section it is linked to, the earliest first.
  final List<ReceiptExpense> expenses;

  /// Its date and its amount are known.
  bool get complete => fields.date != null && fields.amount != null;
}

/// A section's receipts of a scout year, those without a date first; [canWrite] for its treasurers;
/// [driveLinked] false while no Drive is linked to put a receipt in.
typedef Receipts = ({bool canWrite, bool driveLinked, List<Receipt> receipts});

/// Global to every section: the Compta is kept, and the members are imported, by scout year.
class ScoutYear {
  const ScoutYear({
    required this.id,
    required this.startYear,
    required this.current,
    this.activities,
    this.members,
  });

  factory ScoutYear.fromJson(Map<String, dynamic> j) => ScoutYear(
    id: j['id'] as int,
    startYear: j['startYear'] as int,
    current: j['current'] as bool,
    activities: j['activities'] as int?,
    members: j['members'] as int?,
  );

  final int id;

  /// 2026 for 2026-2027.
  final int startYear;

  /// The one under way, which administrators choose: the modules open on it, and what an account may do comes
  /// from its members.
  final bool current;

  /// In every section; null where the server does not count them.
  final int? activities;

  /// Imported from Desk; null where the server does not count them.
  final int? members;

  String get label => scoutYearLabel(startYear);
}

/// 2026-2027: like a school year, a scout year runs from one September to the next.
String scoutYearLabel(int startYear) => '$startYear-${startYear + 1}';

/// The start of the scout year [day] falls in.
int scoutYearOf(DateTime day) => day.month >= 9 ? day.year : day.year - 1;

/// Of one scout year, in one section, or in several for a common one.
class Activity {
  const Activity({
    required this.id,
    required this.yearId,
    required this.name,
    required this.common,
    required this.sectionIds,
    required this.closedSectionIds,
    required this.usedSectionIds,
    required this.canEdit,
  });

  factory Activity.fromJson(Map<String, dynamic> j) => Activity(
    id: j['id'] as int,
    yearId: j['yearId'] as int,
    name: j['name'] as String,
    common: j['common'] as bool,
    sectionIds: [for (final s in j['sectionIds'] as List) s as int],
    closedSectionIds: [for (final s in j['closedSectionIds'] as List) s as int],
    // The books of a section do not say it, nor does a page the device kept before it was said.
    usedSectionIds: (j['usedSectionIds'] as List? ?? const []).cast<int>(),
    canEdit: j['canEdit'] as bool,
  );

  final int id;
  final int yearId;
  final String name;

  /// Entered by the unit staff's treasurers for the sections they chose.
  final bool common;
  final List<int> sectionIds;

  /// Those of [sectionIds] whose treasurers closed it: there, its expenses and income no longer
  /// change, but for the day their debtors and creditors are repaid, and none is added to it.
  final List<int> closedSectionIds;

  /// Those of [sectionIds] with expenses or income in it.
  final List<int> usedSectionIds;

  /// The member may rename or delete it.
  final bool canEdit;

  bool closedIn(int sectionId) => closedSectionIds.contains(sectionId);
}

/// The keys are the server's.
enum CategoryKind { expense, income }

/// Of the unit, for every section and scout year: what an expense was for, or where an income came
/// from.
class ComptaCategory {
  const ComptaCategory({
    required this.id,
    required this.kind,
    required this.name,
  });

  factory ComptaCategory.fromJson(Map<String, dynamic> j) => ComptaCategory(
    id: j['id'] as int,
    kind: CategoryKind.values.byName(j['kind'] as String),
    name: j['name'] as String,
  );

  final int id;
  final CategoryKind kind;
  final String name;
}

/// Of one entry's amount, the part in one category; [categoryId] null for « Autre », none of the
/// unit's.
typedef EntryLine = ({int? categoryId, int amount});

/// What the treasurer enters for an expense or an income; amounts in cents.
typedef EntryFields = ({
  DateTime date,
  int amount,
  int activityId,
  List<EntryLine> categories,
  String description,
  int? counterpartyId,

  /// The day an invoice is to be paid by, its supplier the counterparty; null for any other entry.
  DateTime? dueOn,

  /// The day the counterparty was repaid or paid, or paid what they owed.
  DateTime? repaidOn,
  int? bankAccountId,
});

/// An expense or an income of a section, for one of its activities.
class Entry {
  const Entry({
    required this.id,
    required this.kind,
    required this.fields,
    this.counterpartyName,
    this.personId,
    this.partyId,
    this.batchId,
    required this.receipts,
    required this.receiptIds,
    this.waiting = false,
  });

  factory Entry.fromJson(Map<String, dynamic> j) => Entry(
    id: j['id'] as int,
    kind: CategoryKind.values.byName(j['kind'] as String),
    fields: (
      date: DateTime.parse(j['date'] as String),
      amount: j['amount'] as int,
      activityId: j['activityId'] as int,
      categories: [
        for (final c in (j['categories'] as List).cast<Map<String, dynamic>>())
          (categoryId: c['categoryId'] as int?, amount: c['amount'] as int),
      ],
      description: j['description'] as String,
      counterpartyId: j['counterpartyId'] as int?,
      dueOn: j['dueOn'] == null ? null : DateTime.parse(j['dueOn'] as String),
      repaidOn: j['repaidOn'] == null
          ? null
          : DateTime.parse(j['repaidOn'] as String),
      bankAccountId: j['bankAccountId'] as int?,
    ),
    counterpartyName: j['counterpartyName'] as String?,
    personId: j['personId'] as int?,
    partyId: j['partyId'] as int?,
    batchId: j['batchId'] as int?,
    receipts: j['receipts'] as int,
    // A page the device kept before the invoices has none.
    receiptIds: (j['receiptIds'] as List? ?? const []).cast<int>(),
    waiting: j['waiting'] == true,
  );

  final int id;
  final CategoryKind kind;
  final EntryFields fields;
  final String? counterpartyName;

  /// The member of the unit its counterparty is; null for someone from outside.
  final int? personId;

  /// The first counterparty of the person its counterparty is: a member who owes the section and
  /// advanced it an expense is one person, as is someone from outside the unit under one name.
  final int? partyId;

  /// Shared by the incomes charged at once to members of the section.
  final int? batchId;

  /// How many receipts prove it.
  final int receipts;
  final List<int> receiptIds;

  /// Kept on the device, for the server has not received it yet.
  final bool waiting;

  bool get invoice => fields.dueOn != null;
}

/// The invoices of [entries] not paid yet, the first due first.
List<Entry> unpaidInvoices(Iterable<Entry> entries) => [
  for (final e in entries)
    if (e.invoice && e.fields.repaidOn == null) e,
]..sort((a, b) => a.fields.dueOn!.compareTo(b.fields.dueOn!));

/// Who advanced an expense in a section's stead, to be repaid, or invoiced it (its creditor), or
/// owes the section an income (its debtor): one of the unit's members ([personId]) or someone from outside.
class Counterparty {
  const Counterparty({
    required this.id,
    required this.kind,
    this.personId,
    required this.name,
    this.email,
    this.iban,
  });

  factory Counterparty.fromJson(Map<String, dynamic> j) => Counterparty(
    id: j['id'] as int?,
    kind: CategoryKind.values.byName(j['kind'] as String),
    personId: j['personId'] as int?,
    name: j['name'] as String,
    email: j['email'] as String?,
    iban: j['iban'] as String?,
  );

  /// Null for one of the section's members, its debtor or creditor by default, not yet in the
  /// unit's list: choosing them adds them.
  final int? id;

  /// A creditor of expenses or a debtor of incomes: two lists.
  final CategoryKind kind;
  final int? personId;
  final String name;
  final String? email;

  /// Without spaces.
  final String? iban;
}

/// Whom a reminder may be sent to: the debtor or the creditor at their own address ([kind] null), or
/// one of the contacts Desk gives a member, [kind] then Desk's word for them (« Père », « Mère »,
/// « Autre »).
typedef ReminderRecipient = ({String? kind, String name, String email});

/// A reminder sent; [sentBy] is null once the account that sent it is deleted.
typedef SentReminder = ({DateTime sentAt, List<String> to, String? sentBy});

/// The e-mail that tells someone what they still owe a section for a scout year, and what it still
/// owes them.
typedef Reminder = ({
  /// False on a server that sends no e-mail.
  bool mail,
  List<ReminderRecipient> recipients,

  /// The e-mail as it would leave now; null once all is settled. [qr] is what its payment QR code
  /// says, of what they owe less what they are owed; null when that is not above zero, or the section
  /// has no bank account to pay into.
  ({String subject, String text, String? qr})? preview,

  /// Those already sent, the latest first.
  List<SentReminder> sent,
});

/// Money a section moves between its cash (account null) and its bank accounts, in cents.
typedef TransferFields = ({
  DateTime date,
  int amount,
  int? fromAccountId,
  int? toAccountId,
  String? description,
});

enum TransferKind {
  /// From the cash to an account.
  deposit,

  /// From an account to the cash.
  withdrawal,

  /// From one account to another.
  betweenAccounts,
}

class Transfer {
  const Transfer({required this.id, required this.fields});

  factory Transfer.fromJson(Map<String, dynamic> j) => Transfer(
    id: j['id'] as int,
    fields: (
      date: DateTime.parse(j['date'] as String),
      amount: j['amount'] as int,
      fromAccountId: j['fromAccountId'] as int?,
      toAccountId: j['toAccountId'] as int?,
      description: j['description'] as String?,
    ),
  );

  final int id;
  final TransferFields fields;

  TransferKind get kind =>
      transferKindOf(fields.fromAccountId, fields.toAccountId);
}

TransferKind transferKindOf(int? fromAccountId, int? toAccountId) =>
    switch ((fromAccountId, toAccountId)) {
      (null, _) => TransferKind.deposit,
      (_, null) => TransferKind.withdrawal,
      _ => TransferKind.betweenAccounts,
    };

/// An expense, an income or a transfer of the books, as it moves the money of one bank account.
class BankOperation {
  const BankOperation({
    required this.entryId,
    required this.transferId,
    required this.amount,
    required this.date,
    required this.outstanding,
    required this.description,
    required this.counterpartyName,
    required this.activity,
    required this.transferKind,
  });

  factory BankOperation.fromJson(Map<String, dynamic> j) => BankOperation(
    entryId: j['entryId'] as int?,
    transferId: j['transferId'] as int?,
    amount: j['amount'] as int,
    date: DateTime.parse(j['date'] as String),
    outstanding: j['outstanding'] as bool,
    description: j['description'] as String?,
    counterpartyName: j['counterpartyName'] as String?,
    activity: j['activity'] as String?,
    transferKind: j['transferId'] == null
        ? null
        : transferKindOf(j['fromAccountId'] as int?, j['toAccountId'] as int?),
  );

  /// One of the two, the other null.
  final int? entryId;
  final int? transferId;

  /// In cents, below zero when it leaves the account.
  final int amount;
  final DateTime date;

  /// Still to pay: matched with a line, it is paid that day, through that account.
  final bool outstanding;

  /// Null for a transfer without one.
  final String? description;
  final String? counterpartyName;

  /// An entry's.
  final String? activity;
  final TransferKind? transferKind;

  bool same(BankOperation o) =>
      entryId == o.entryId && transferId == o.transferId;
}

/// A line of the statements imported for a bank account.
class BankLine {
  const BankLine({
    required this.id,
    required this.date,
    required this.amount,
    required this.label,
    required this.counterpartyName,
    required this.counterpartyIban,
    required this.communication,
    required this.ignored,
    required this.operations,
    required this.suggested,
  });

  factory BankLine.fromJson(Map<String, dynamic> j) => BankLine(
    id: j['id'] as int,
    date: DateTime.parse(j['date'] as String),
    amount: j['amount'] as int,
    label: j['label'] as String,
    counterpartyName: j['counterpartyName'] as String?,
    counterpartyIban: j['counterpartyIban'] as String?,
    communication: j['communication'] as String?,
    ignored: j['ignored'] as bool,
    operations: bankOperationsFromJson(j['operations']),
    suggested: bankOperationsFromJson(j['suggested']),
  );

  final int id;
  final DateTime date;

  /// In cents, below zero when it leaves the account.
  final int amount;

  /// The bank's words for it: « Paiement Bancontact ».
  final String label;
  final String? counterpartyName;
  final String? counterpartyIban;
  final String? communication;

  /// Left out of the books.
  final bool ignored;

  /// Those it is matched with.
  final List<BankOperation> operations;

  /// Those the server finds the most likely, none when it cannot tell.
  final List<BankOperation> suggested;

  /// What [operations] do not explain of it.
  int get rest => restOf(operations);
  int restOf(Iterable<BankOperation> chosen) =>
      chosen.fold(amount, (rest, o) => rest - o.amount);

  bool get matched => operations.isNotEmpty && rest == 0;
}

List<BankOperation> bankOperationsFromJson(Object? list) => [
  for (final o in list as List)
    BankOperation.fromJson(o as Map<String, dynamic>),
];

/// A bank account beside its statements of a scout year.
typedef BankLines = ({
  BankAccount account,

  /// The latest first.
  List<BankLine> lines,

  /// Those of the books matched with no line of the account, and those still to pay.
  List<BankOperation> operations,
});

/// What a line of a statement is: [operations], none for a line still to match, or out of the books.
typedef BankMatch = ({
  int lineId,
  List<BankOperation> operations,
  bool ignored,
});

/// 2026-09-14, as the server keeps a day.
String isoDate(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// 2026-09-14T14:00, as the server keeps the hour of a booking.
String isoTime(DateTime d) =>
    '${isoDate(d)}T${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// A bank account as a treasurer of the unit staff enters it: its IBAN as typed.
typedef BankAccountFields = ({
  String name,
  String holder,
  String iban,
  int openingBalance,
});

/// A section's income and expenses of a scout year, in cents.
typedef Balance = ({int income, int expenses});

/// A member of the unit in one of their sections, there an animé or else an animateur ([leader]), as
/// all of the Route and of the unit staff are, with their sizaine or their patrouille ([patrol]);
/// listed once for each section they are in.
class SectionMember {
  const SectionMember({
    required this.id,
    required this.name,
    required this.sectionName,
    required this.leader,
    this.patrol,
  });

  factory SectionMember.fromJson(Map<String, dynamic> j) => SectionMember(
    id: j['id'] as int,
    name: j['name'] as String,
    sectionName: j['sectionName'] as String,
    leader: j['leader'] as bool,
    patrol: j['patrol'] as String?,
  );

  final int id;
  final String name;
  final String sectionName;
  final bool leader;
  final String? patrol;
}

/// A section's page for a scout year: its expenses and income and its transfers, the latest first,
/// its activities that year and its bank accounts, with the unit's categories that entering one
/// needs.
typedef SectionBooks = ({
  Section section,
  ScoutYear year,
  bool canWrite,
  bool unitTreasurer,

  /// Who reads every section's books.
  bool unitStaff,

  /// False while no Drive is linked to put a receipt in.
  bool driveLinked,
  List<Activity> activities,
  List<ComptaCategory> categories,
  List<BankAccount> bankAccounts,
  List<Counterparty> counterparties,
  List<SectionMember> members,
  List<Entry> entries,

  /// By member of the unit, their totem and their louveteau totem, for a search among counterparties.
  Map<int, List<String>> totems,
  List<Transfer> transfers,

  /// What the cash (under null) and each bank account hold on [balancesOn]: today, or the last day
  /// of the year once over.
  Map<int?, int> balances,
  DateTime balancesOn,

  /// What the cash held before the section's first operation recorded.
  int cashOpeningBalance,
});

/// The activities of [books] an expense or an income may be entered in.
List<Activity> openActivities(SectionBooks books) => [
  for (final a in books.activities)
    if (!a.closedIn(books.section.id)) a,
];

/// Of some entries, in cents: the income their debtors still owe, and the expenses still to repay
/// their creditors, invoices included.
typedef Outstanding = ({int due, int toRepay});

Outstanding outstandingOf(Iterable<Entry> entries) {
  var due = 0, toRepay = 0;
  for (final e in entries) {
    if (e.fields.counterpartyId == null || e.fields.repaidOn != null) continue;
    if (e.kind == CategoryKind.income) {
      due += e.fields.amount;
    } else {
      toRepay += e.fields.amount;
    }
  }
  return (due: due, toRepay: toRepay);
}

/// An income someone owes, or an expense they advanced, of any section, with its section's and its
/// activity's names.
typedef UnitEntry = ({
  Entry entry,
  int sectionId,
  String section,
  String activity,
});

UnitEntry unitEntryFromJson(Map<String, dynamic> j) => (
  entry: Entry.fromJson(j),
  sectionId: j['sectionId'] as int,
  section: j['sectionName'] as String,
  activity: j['activityName'] as String,
);

/// A member of one of the unit's families, with the income they owe and the expenses they advanced
/// in a scout year.
class FamilyMember {
  const FamilyMember({
    required this.id,
    required this.firstName,
    required this.lastName,
    required this.sections,
    required this.entries,
  });

  factory FamilyMember.fromJson(Map<String, dynamic> j) => FamilyMember(
    id: j['id'] as int,
    firstName: j['firstName'] as String,
    lastName: j['lastName'] as String,
    sections: [for (final s in j['sections'] as List) s as String],
    entries: [
      for (final e in (j['entries'] as List).cast<Map<String, dynamic>>())
        unitEntryFromJson(e),
    ],
  );

  final int id;
  final String firstName;
  final String lastName;
  final List<String> sections;

  /// The latest first.
  final List<UnitEntry> entries;

  String get name => '$firstName $lastName';
}

/// Members who share an e-mail address, a phone number or an address in Desk.
class Family {
  const Family({required this.key, required this.members});

  factory Family.fromJson(Map<String, dynamic> j) => Family(
    key: j['key'] as String,
    members: [
      for (final m in (j['members'] as List).cast<Map<String, dynamic>>())
        FamilyMember.fromJson(m),
    ],
  );

  /// Stands for the family in its address, until an import makes it otherwise.
  final String key;

  /// By name.
  final List<FamilyMember> members;

  /// « Jungle », « Jungle · Louve »: its members' surnames.
  String get name => {for (final m in members) m.lastName}.join(' · ');

  Iterable<Entry> get entries => [
    for (final m in members)
      for (final e in m.entries) e.entry,
  ];
}

/// Someone's part in some entries of one kind, in cents: [total] the amount of [count] of them,
/// [repaid] what of it they have repaid, or been repaid.
typedef Tally = ({int count, int total, int repaid});

const _noTally = (count: 0, total: 0, repaid: 0);

/// What a debtor still owes, or a creditor is still owed.
int remainingOf(Tally tally) => tally.total - tally.repaid;

/// Someone in some entries, once whether they owe the section income, advanced it expenses or both:
/// [income] the incomes they owe, [expenses] the expenses they advanced.
typedef PartyBalance = ({
  int partyId,
  int? personId,
  String name,
  Tally income,
  Tally expenses,
});

/// Those of [entries] with a creditor or a debtor, by person, in the order first met.
List<PartyBalance> partyBalancesOf(Iterable<Entry> entries) {
  final balances = <int, PartyBalance>{};
  for (final e in entries) {
    final id = e.partyId;
    if (id == null) continue;
    final b =
        balances[id] ??
        (
          partyId: id,
          personId: e.personId,
          name: e.counterpartyName!,
          income: _noTally,
          expenses: _noTally,
        );
    Tally plus(Tally t) => (
      count: t.count + 1,
      total: t.total + e.fields.amount,
      repaid: t.repaid + (e.fields.repaidOn == null ? 0 : e.fields.amount),
    );
    balances[id] = e.kind == CategoryKind.income
        ? (
            partyId: id,
            personId: b.personId,
            name: b.name,
            income: plus(b.income),
            expenses: b.expenses,
          )
        : (
            partyId: id,
            personId: b.personId,
            name: b.name,
            income: b.income,
            expenses: plus(b.expenses),
          );
  }
  return [...balances.values];
}

/// The income and expenses of [entries].
Balance balanceOf(Iterable<Entry> entries) {
  var income = 0, expenses = 0;
  for (final e in entries) {
    if (e.kind == CategoryKind.income) {
      income += e.fields.amount;
    } else {
      expenses += e.fields.amount;
    }
  }
  return (income: income, expenses: expenses);
}

/// A section whose books the member reads.
class ComptaSection {
  const ComptaSection({
    required this.section,
    required this.canWrite,
    required this.member,
    required this.hasBankAccount,
    required this.totals,
  });

  factory ComptaSection.fromJson(Map<String, dynamic> j) => ComptaSection(
    section: Section.fromJson(j),
    canWrite: j['canWrite'] == true,
    member: j['member'] == true,
    hasBankAccount: j['hasBankAccount'] == true,
    totals: {
      for (final t in (j['totals'] as List).cast<Map<String, dynamic>>())
        t['yearId'] as int: (
          income: t['income'] as int,
          expenses: t['expenses'] as int,
        ),
    },
  );

  final Section section;

  /// The member is one of its treasurers.
  final bool canWrite;

  /// The member is one of its animateurs, rather than reading it from the unit staff.
  final bool member;

  /// A deposit or a withdrawal needs one of its accounts at least.
  final bool hasBankAccount;

  /// By the id of each scout year.
  final Map<int, Balance> totals;
}

class BankAccount {
  const BankAccount({
    required this.id,
    required this.name,
    required this.holder,
    required this.iban,
    required this.isDefault,
    required this.openingBalance,
  });

  factory BankAccount.fromJson(Map<String, dynamic> j) => BankAccount(
    id: j['id'] as int,
    name: j['name'] as String,
    holder: j['holder'] as String?,
    iban: j['iban'] as String,
    isDefault: j['isDefault'] == true,
    openingBalance: j['openingBalance'] as int,
  );

  final int id;
  final String name;

  /// Whom the bank knows the account by, checked against the IBAN of a transfer; null for one
  /// recorded before it was asked, until a treasurer enters it.
  final String? holder;

  /// Without spaces: BE68539007547034.
  final String iban;

  /// The one suggested for the section's expenses and income.
  final bool isDefault;

  /// What it held before the section's first operation recorded, in cents.
  final int openingBalance;

  String get spacedIban => spaced(iban);
}

/// An IBAN as printed on a bank card: BE68 5390 0754 7034.
String spaced(String iban) => [
  for (var i = 0; i < iban.length; i += 4)
    iban.substring(i, i + 4 > iban.length ? iban.length : i + 4),
].join(' ');

/// A member arriving in a year's registry, or leaving it, with the sections they join or leave.
typedef DeskMoving = ({String name, String? totem, List<String> sections});

/// A member whose sections change, [from] those they were in.
typedef DeskChanging = ({
  String name,
  String? totem,
  List<String> from,
  List<String> sections,
});

/// A member as a Desk file lists them in a section.
typedef DeskListed = ({
  String name,
  String? totem,
  List<String> functions,
  String? patrol,
});

/// What a Desk import does, or would do.
class DeskImport {
  const DeskImport({
    required this.people,
    required this.comparedTo,
    required this.arriving,
    required this.moving,
    required this.leaving,
    required this.delegates,
    required this.sections,
  });

  factory DeskImport.fromJson(Map<String, dynamic> j) {
    String name(Map<String, dynamic> p) => '${p['firstName']} ${p['lastName']}';
    List<String> strings(Object? list) => [
      for (final s in list as List) s as String,
    ];
    DeskListed listed(Map<String, dynamic> p) => (
      name: name(p),
      totem: totemShown(p['totem'] as String?, p['cubTotem'] as String?),
      functions: strings(p['functions']),
      patrol: p['patrol'] as String?,
    );
    List<DeskMoving> moving(Object? list) => [
      for (final p in (list as List).cast<Map<String, dynamic>>())
        (
          name: name(p),
          totem: totemShown(p['totem'] as String?, p['cubTotem'] as String?),
          sections: strings(p['sections']),
        ),
    ];
    return DeskImport(
      people: j['people'] as int,
      comparedTo: j['comparedTo'] as int?,
      arriving: moving(j['arriving']),
      moving: [
        for (final p in (j['moving'] as List).cast<Map<String, dynamic>>())
          (
            name: name(p),
            totem: totemShown(p['totem'] as String?, p['cubTotem'] as String?),
            from: strings(p['from']),
            sections: strings(p['sections']),
          ),
      ],
      leaving: moving(j['leaving']),
      delegates: [
        for (final p in (j['delegates'] as List).cast<Map<String, dynamic>>())
          listed(p),
      ],
      sections: [
        for (final s in (j['sections'] as List).cast<Map<String, dynamic>>())
          (
            name: s['name'] as String,
            branch: Branch.values.byName(s['branch'] as String),
            members: s['members'] as int,
            state: DeskSectionState.values.byName(s['state'] as String),
            people: [
              for (final p
                  in (s['people'] as List).cast<Map<String, dynamic>>())
                listed(p),
            ],
          ),
      ],
    );
  }

  /// In the file.
  final int people;

  /// The start of the scout year the file is compared with: its own once imported, else the last
  /// one imported before it; null for the first of all.
  final int? comparedTo;

  /// Not in the year compared with.
  final List<DeskMoving> arriving;
  final List<DeskChanging> moving;

  /// In the year compared with, no longer in Desk.
  final List<DeskMoving> leaving;

  /// Their [DeskListed.functions] the roles of délégué and suppléant délégué, which put no one in
  /// the unit staff.
  final List<DeskListed> delegates;
  final List<
    ({
      String name,
      Branch branch,
      int members,
      DeskSectionState state,
      List<DeskListed> people,
    })
  >
  sections;
}

enum DeskSectionState {
  kept,

  /// A section made here before, which Desk's of the same name joins.
  linked,
  created,
}

class DeskImportDone {
  const DeskImportDone({required this.at, required this.people, this.by});

  factory DeskImportDone.fromJson(Map<String, dynamic> j) => DeskImportDone(
    at: DateTime.fromMillisecondsSinceEpoch(j['at'] as int),
    people: j['people'] as int,
    by: j['by'] as String?,
  );

  final DateTime at;
  final int people;

  /// Null once that account is deleted.
  final String? by;
}

/// Why an article's activity is no longer its sales' by default, the article to edit.
enum ActivityIssue {
  closed('closed'),
  otherYear('other_year'),
  notListed('not_listed');

  const ActivityIssue(this.key);

  final String key;

  static ActivityIssue? parse(String? key) =>
      key == null ? null : values.firstWhere((i) => i.key == key);
}

/// A list of the section's articles; an article is sold while one of its lists is on sale.
typedef ArticleList = ({int id, String name, bool onSale});

/// An article a section sells, at [price] cents; each line of its sales takes its activity and its
/// category, for the treasurer to validate it into by default.
class Article {
  const Article({
    required this.id,
    required this.listIds,
    required this.name,
    required this.price,
    required this.activityId,
    required this.categoryId,
    required this.onSale,
    required this.imageId,
    required this.activityIssue,
  });

  factory Article.fromJson(Map<String, dynamic> j) => Article(
    id: j['id'] as int,
    // A page the device kept has the one list an article was in or, from before the lists, none
    // (AppState.shop).
    listIds: switch (j['listIds']) {
      final List ids => ids.cast<int>(),
      _ => [j['listId'] as int? ?? 0],
    },
    name: j['name'] as String,
    price: j['price'] as int,
    activityId: j['activityId'] as int?,
    categoryId: j['categoryId'] as int?,
    // Absent from a page the device kept when every article was on sale.
    onSale: j['onSale'] != false,
    imageId: j['imageId'] as int?,
    activityIssue: ActivityIssue.parse(j['activityIssue'] as String?),
  );

  final int id;

  /// One at least.
  final List<int> listIds;
  final String name;
  final int price;

  /// An activity of its section, open, of the current year; null for none.
  final int? activityId;

  /// An income category; null for « Autre ».
  final int? categoryId;

  final bool onSale;

  /// Null without an image.
  final int? imageId;

  /// Its activity is no longer one it may have: the article is to edit.
  final ActivityIssue? activityIssue;
}

/// What an animateur enters of an article: [activityId] null for none, [categoryId] null for
/// « Autre »; [image] null leaves the article the one it has, and its jpeg null takes it away.
typedef ArticleFields = ({
  List<int> listIds,
  String name,
  int price,
  int? activityId,
  int? categoryId,
  bool onSale,
  ({Uint8List? jpeg})? image,
});

/// What a sale sold of one article, at its name and price then; [articleId] null once the article
/// is deleted. [activityId] and [categoryId] are the article's then, the treasurer's choice by
/// default (null: none, and « Autre »). [entryId] is the income of the section it went into, once
/// validated.
typedef SaleLine = ({
  int id,
  int? articleId,
  String name,
  int price,
  int quantity,
  int? activityId,
  int? categoryId,
  int? entryId,
});

class Sale {
  const Sale({
    required this.id,
    required this.reference,
    required this.sectionId,
    this.waiting = false,
    required this.date,
    required this.amount,
    required this.lines,
    required this.description,
    required this.bankAccountId,
    required this.paid,
    required this.debtor,
    required this.seller,
    required this.qr,
  });

  factory Sale.fromJson(Map<String, dynamic> j) => Sale(
    id: j['id'] as int,
    reference: j['reference'] as String?,
    sectionId: j['sectionId'] as int,
    waiting: j['waiting'] == true,
    date: DateTime.parse(j['date'] as String),
    amount: j['amount'] as int,
    lines: [
      for (final l in (j['lines'] as List).cast<Map<String, dynamic>>())
        (
          id: l['id'] as int,
          articleId: l['articleId'] as int?,
          name: l['name'] as String,
          price: l['price'] as int,
          quantity: l['quantity'] as int,
          activityId: l['activityId'] as int?,
          categoryId: l['categoryId'] as int?,
          entryId: l['entryId'] as int?,
        ),
    ],
    description: j['description'] as String,
    bankAccountId: j['bankAccountId'] as int?,
    paid: j['paid'] as bool,
    debtor: j['debtor'] as String?,
    seller: j['seller'] as String?,
    qr: j['qr'] as String?,
  );

  final int id;

  /// What a sale made without a connection is called in place of a number.
  final String? reference;
  final int sectionId;

  /// Kept on the device, for the server has not received it yet.
  final bool waiting;
  final DateTime date;
  final int amount;
  final List<SaleLine> lines;

  /// « 12 », or « K7Q2MX »: what its QR code, the books and the app call it.
  String get number => reference ?? '$id';

  /// « Vente 12 : 3 × Calendrier, 2 × Gaufres », the description of the income it becomes.
  final String description;

  /// The account its QR code gave, and it was paid to; null when paid in cash, or when the section
  /// had no account.
  final int? bankAccountId;
  final bool paid;

  /// The name of the member it was sold to on credit; null for a sale paid, or to pay, at once.
  final String? debtor;

  /// The name of the account that sold it; null once that account is deleted.
  final String? seller;

  /// What its payment QR code says, while it waits to be paid to an account whose holder is known.
  final String? qr;

  /// Each of its lines is in an income of the section.
  bool get inBooks => lines.every((l) => l.entryId != null);

  /// Paid, or on credit to a member: nothing more is asked of its buyer in the Ventes.
  bool get over => paid || debtor != null;

  /// Over, received by the server, and not yet wholly in incomes of the section.
  bool get toValidate => over && !inBooks && !waiting;

  /// What its lines not yet in the books amount to.
  int get amountToValidate => lines
      .where((l) => l.entryId == null)
      .fold(0, (sum, l) => sum + l.price * l.quantity);
}

/// A section in the Ventes: whether the member sells there, as one of its animateurs, and makes its
/// sales incomes, as one of its treasurers; how many of them wait to be paid and to be validated.
class SalesSection {
  const SalesSection({
    required this.section,
    required this.canSell,
    required this.canValidate,
    required this.unpaid,
    required this.toValidate,
  });

  factory SalesSection.fromJson(Map<String, dynamic> j) => SalesSection(
    section: Section.fromJson(j),
    canSell: j['canSell'] as bool,
    canValidate: j['canValidate'] as bool,
    unpaid: j['unpaid'] as int,
    toValidate: j['toValidate'] as int,
  );

  final Section section;
  final bool canSell;
  final bool canValidate;
  final int unpaid;
  final int toValidate;
}

/// The section's default account, which a sale's QR code gives.
typedef SalesAccount = ({int id, String name, String? holder, String iban});

/// An activity of the section, in a scout year, that its articles and its sales may be of, unless
/// closed.
typedef SalesActivity = ({int id, int yearId, String name, bool closed});

/// A section's page in the Ventes: its lists of articles and every sale it made, the latest first; its
/// activities of every year and the unit's income categories; the unit's [members], for its
/// animateurs to sell to on credit. [driveLinked] false while no Drive is linked to put an article's
/// image in.
typedef Shop = ({
  Section section,
  bool canSell,
  bool canValidate,
  bool driveLinked,
  List<ArticleList> lists,
  List<Article> articles,
  SalesAccount? account,
  List<PersonSummary> members,
  List<Sale> sales,
  List<ScoutYear> years,
  List<SalesActivity> activities,
  List<ComptaCategory> categories,
});

/// A scout year's dues, in cents: an animé's by how many animés their family has in the unit (three
/// and more as three), each paying it; an animateur's; a member of the Route's, whatever their
/// family, who does not count among its animés; and [solidarity], what their e-mail suggests to add.
typedef DuesRates = ({
  int one,
  int two,
  int three,
  int leader,
  int route,
  int solidarity,
});

/// What a member paid in solidarity, an income of the unit staff's books beside their dues.
typedef SolidarityPayment = ({int entryId, int amount, DateTime paidOn});

/// The e-mail that asks for a member's dues, and its reminder; [id] the server's word for it.
enum DuesEmailKind {
  first('dues'),
  reminder('dues_reminder');

  const DuesEmailKind(this.id);

  final String id;
}

/// Whom a dues e-mail is written to, each with a text of its own; [suffix] tells them apart in the
/// server's word for it.
enum DuesReader {
  parents(''),
  themself('_themself');

  const DuesReader(this.suffix);

  final String suffix;
}

/// The subject and the body of a kind of e-mails, with fields such as « {prénom} » that each fills.
typedef EmailText = ({String subject, String body});

/// The unit's text of a kind of e-mails, and the one it had at first.
typedef EmailTemplate = ({EmailText current, EmailText original});

/// The e-mail for a member's dues as it would leave now; [qrs] say what each of its payment QR codes
/// says, under its label.
typedef DuesEmail = ({
  List<String> to,
  String subject,
  String text,
  List<({String label, String qr})> qrs,
});

/// An income of the unit staff's books that a member owes for a year's dues, until [repaidOn].
typedef Due = ({int entryId, int amount, DateTime? repaidOn});

/// A member of the unit with what they owe for a scout year, the [ownAmount] their treasurer set or
/// else the [amount] the rule gives, and the dues generated for it.
class DuesMember {
  const DuesMember({
    required this.id,
    required this.firstName,
    required this.lastName,
    required this.totem,
    required this.cubTotem,
    required this.sections,
    required this.leader,
    required this.route,
    required this.amount,
    required this.ownAmount,
    required this.dues,
    required this.emailTo,
    required this.emailedAt,
    required this.remindedAt,
    required this.solidarity,
  });

  factory DuesMember.fromJson(Map<String, dynamic> j) => DuesMember(
    id: j['id'] as int,
    firstName: j['firstName'] as String,
    lastName: j['lastName'] as String,
    totem: j['totem'] as String?,
    cubTotem: j['cubTotem'] as String?,
    sections: [for (final s in j['sections'] as List) s as String],
    leader: j['leader'] as bool,
    route: j['route'] as bool,
    amount: j['amount'] as int,
    ownAmount: j['ownAmount'] as int?,
    dues: [
      for (final d in (j['dues'] as List).cast<Map<String, dynamic>>())
        (
          entryId: d['entryId'] as int,
          amount: d['amount'] as int,
          repaidOn: d['repaidOn'] == null
              ? null
              : DateTime.parse(d['repaidOn'] as String),
        ),
    ],
    emailTo: (j['emailTo'] as List).cast<String>(),
    emailedAt: _at(j['emailedAt'] as int?),
    remindedAt: _at(j['remindedAt'] as int?),
    solidarity: [
      for (final p in (j['solidarity'] as List).cast<Map<String, dynamic>>())
        (
          entryId: p['entryId'] as int,
          amount: p['amount'] as int,
          paidOn: DateTime.parse(p['paidOn'] as String),
        ),
    ],
  );

  final int id;
  final String firstName;
  final String lastName;
  final String? totem;
  final String? cubTotem;
  final List<String> sections;

  /// An animateur of a section other than the Route, who pays an animateur's dues.
  final bool leader;

  /// A member of the Route who is no [leader], who pays its dues.
  final bool route;
  final int amount;
  final int? ownAmount;
  final List<Due> dues;

  /// Whom the e-mail for their dues goes to, empty when Desk gives no address.
  final List<String> emailTo;

  /// When they were last sent it, and its reminder, for this year.
  final DateTime? emailedAt;
  final DateTime? remindedAt;
  final List<SolidarityPayment> solidarity;

  static DateTime? _at(int? ms) =>
      ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);

  DateTime? sentAt(DuesEmailKind kind) => switch (kind) {
    DuesEmailKind.first => emailedAt,
    DuesEmailKind.reminder => remindedAt,
  };

  /// The first e-mail until they were sent one, a reminder from then on.
  DuesEmailKind get nextEmail => emailedAt == null && remindedAt == null
      ? DuesEmailKind.first
      : DuesEmailKind.reminder;

  String get name => '$firstName $lastName';

  bool get owes => dues.any((d) => d.repaidOn == null);

  /// Their dues still to pay.
  int get owed =>
      dues.fold(0, (sum, d) => d.repaidOn == null ? sum + d.amount : sum);

  int get generated => dues.fold(0, (sum, d) => sum + d.amount);

  /// What they are asked, or will be once their dues are generated.
  int get asked => dues.isEmpty ? ownAmount ?? amount : generated;

  /// Not one who owes nothing.
  bool get toGenerate => dues.isEmpty && asked > 0;
}

/// The members of one family, or a member alone.
class DuesFamily {
  const DuesFamily({
    required this.key,
    required this.animes,
    required this.members,
  });

  factory DuesFamily.fromJson(Map<String, dynamic> j) => DuesFamily(
    key: j['key'] as String?,
    animes: j['animes'] as int,
    members: [
      for (final m in (j['members'] as List).cast<Map<String, dynamic>>())
        DuesMember.fromJson(m),
    ],
  );

  /// Null for a member alone.
  final String? key;

  /// Its members neither animateurs nor of the Route.
  final int animes;

  /// By name.
  final List<DuesMember> members;

  /// « Jungle », « Jungle · Louve »: its members' surnames.
  String get name => {for (final m in members) m.lastName}.join(' · ');
}

/// A scout year's dues: its amounts, those of the year [ratesFrom] starts (null: the unit's, none
/// entered yet), and every family of the unit. [canEdit] for the unit staff's treasurers, who
/// generate them as incomes of [books], in one of its open [activities] of the year, and send their
/// e-mails, unless the server sends none ([mail]). [solidarityPaid] is all that was paid in
/// solidarity, even by someone who has left the unit since.
typedef YearDues = ({
  ScoutYear year,
  DuesRates rates,
  int? ratesFrom,
  bool canEdit,
  bool mail,
  Section? books,
  List<({int id, String name})> activities,
  List<ComptaCategory> categories,
  List<DuesFamily> families,
  int solidarityPaid,
});

/// A place of the unit's that the sections book; [needsApproval]: by the unit staff, before the
/// booking is confirmed.
class Room {
  const Room({
    required this.id,
    required this.name,
    required this.needsApproval,
    required this.color,
  });

  factory Room.fromJson(Map<String, dynamic> j) => Room(
    id: j['id'] as int,
    name: j['name'] as String,
    needsApproval: j['needsApproval'] as bool,
    color: j['color'] as int,
  );

  final int id;
  final String name;
  final bool needsApproval;

  /// Google Calendar's number for it, a key of `eventColors`.
  final int color;
}

enum BookingStatus { pending, confirmed, refused }

/// A room held by a section, from [startsAt] to [endsAt] on Belgium's clocks.
class Booking {
  const Booking({
    required this.id,
    required this.roomId,
    required this.section,
    required this.title,
    required this.startsAt,
    required this.endsAt,
    required this.status,
    required this.inCalendar,
    required this.bookedBy,
    required this.canCancel,
  });

  factory Booking.fromJson(Map<String, dynamic> j) => Booking(
    id: j['id'] as int,
    roomId: j['roomId'] as int,
    section: j['section'] as String,
    title: j['title'] as String,
    startsAt: DateTime.parse(j['startsAt'] as String),
    endsAt: DateTime.parse(j['endsAt'] as String),
    status: BookingStatus.values.byName(j['status'] as String),
    inCalendar: j['inCalendar'] as bool?,
    bookedBy: j['bookedBy'] as String?,
    canCancel: j['canCancel'] as bool,
  );

  final int id;
  final int roomId;
  final String section;
  final String title;
  final DateTime startsAt;
  final DateTime endsAt;
  final BookingStatus status;

  /// Whether the Google Calendar has received it as it is; null for one it does not show.
  final bool? inCalendar;

  /// Null once their account is deleted.
  final String? bookedBy;
  final bool canCancel;

  DateTime get fromDay => DateTime(startsAt.year, startsAt.month, startsAt.day);

  /// The last day it holds its room: one until midnight does not hold it the next day.
  DateTime get toDay {
    final last = endsAt.subtract(const Duration(minutes: 1));
    return DateTime(last.year, last.month, last.day);
  }
}

/// The rooms and their bookings to come, the first to start first. [reads] is false for whoever
/// leads no section; [sections] are those the member books for, and [decides] whether they approve.
/// [meetingsLinked]: whether an administrator chose the calendar of the unit's meetings. [today] is
/// the day in Belgium.
typedef RoomsPage = ({
  bool reads,
  bool decides,
  bool linked,
  bool calendarLinked,
  bool meetingsLinked,
  DateTime today,
  List<Section> sections,
  List<Room> rooms,
  List<Booking> bookings,
});

/// The days from [from] to [to] that fall on [weekday] (1 for a Monday, 7 for a Sunday); every one
/// when null.
List<DateTime> daysBetween(DateTime from, DateTime to, int? weekday) => [
  for (var d = from; !d.isAfter(to); d = DateTime(d.year, d.month, d.day + 1))
    if (weekday == null || d.weekday == weekday) d,
];

/// A task an administrator defined, for whoever plans the tasks to pick it.
class FixedTask {
  const FixedTask({
    required this.id,
    required this.name,
    required this.icon,
    required this.color,
    required this.description,
  });

  factory FixedTask.fromJson(Map<String, dynamic> j) => FixedTask(
    id: j['id'] as int,
    name: j['name'] as String,
    icon: j['icon'] as String,
    color: j['color'] as int,
    description: j['description'] as List?,
  );

  final int id;
  final String name;

  /// A key of `taskIcons`.
  final String icon;

  /// Google Calendar's number for it, a key of `eventColors`.
  final int color;

  /// How it is done, for a `RichTextView`.
  final List<dynamic>? description;
}

/// A task of the premises, to do on [weekday] (1 for a Monday, 7 for a Sunday), or on any day when
/// null; from [startsAt] to [endsAt] (« 18:00 ») when it has hours.
class Task {
  const Task({
    required this.id,
    required this.name,
    required this.description,
    required this.fixed,
    required this.weekday,
    required this.startsAt,
    required this.endsAt,
  });

  factory Task.fromJson(Map<String, dynamic> j) => Task(
    id: j['id'] as int,
    name: j['name'] as String,
    description: j['description'] as List?,
    fixed: switch (j['fixed']) {
      final Map<String, dynamic> fixed => FixedTask.fromJson(fixed),
      _ => null,
    },
    weekday: j['weekday'] as int?,
    startsAt: j['startsAt'] as String?,
    endsAt: j['endsAt'] as String?,
  );

  final int id;
  final String name;

  /// How it is done, for a `RichTextView`; its fixed task's when it has one.
  final List<dynamic>? description;

  /// The fixed task it was planned from; null for one whoever planned it named.
  final FixedTask? fixed;
  final int? weekday;
  final String? startsAt;
  final String? endsAt;
}

/// A section's turn to do a task, once, on one of its days from [fromDay] to [toDay], both among
/// them: those that fall on [weekday], or every one when null, but for the [skippedDays].
class TaskTurn {
  const TaskTurn({
    required this.id,
    required this.taskId,
    required this.sectionId,
    required this.section,
    required this.branch,
    required this.fromDay,
    required this.toDay,
    required this.weekday,
    required this.skippedDays,
    required this.doneOn,
    required this.doneBy,
    required this.inCalendar,
    required this.canDo,
    required this.canOffer,
    required this.offer,
  });

  factory TaskTurn.fromJson(Map<String, dynamic> j) => TaskTurn(
    id: j['id'] as int,
    taskId: j['taskId'] as int,
    sectionId: j['sectionId'] as int,
    section: j['section'] as String,
    branch: Branch.values.byName(j['branch'] as String),
    fromDay: DateTime.parse(j['fromDay'] as String),
    toDay: DateTime.parse(j['toDay'] as String),
    weekday: j['weekday'] as int?,
    skippedDays: {
      // Absent from a page kept on the device by an earlier version of the app.
      for (final day in j['skippedDays'] as List? ?? const [])
        DateTime.parse(day as String),
    },
    doneOn: switch (j['doneOn']) {
      final String day => DateTime.parse(day),
      _ => null,
    },
    doneBy: j['doneBy'] as String?,
    inCalendar: j['inCalendar'] as bool?,
    canDo: j['canDo'] as bool,
    canOffer: j['canOffer'] as bool,
    offer: j['offer'] as String?,
  );

  final int id;
  final int taskId;
  final int sectionId;
  final String section;
  final Branch branch;
  final DateTime fromDay;
  final DateTime toDay;
  final int? weekday;
  final Set<DateTime> skippedDays;
  final DateTime? doneOn;

  /// Null once their account is deleted.
  final String? doneBy;

  /// Whether the Google Calendar has received it as it is; null when none is linked.
  final bool? inCalendar;

  /// Whether the member ticks it done.
  final bool canDo;

  /// Whether the member proposes it to another section.
  final bool canOffer;

  /// The secret of the link by which its section proposes it, for that section alone.
  final String? offer;

  /// The days it may be done on, the first one first.
  List<DateTime> get days => [
    for (final d in daysBetween(fromDay, toDay, weekday))
      if (!skippedDays.contains(d)) d,
  ];

  /// The days a calendar shows it on: the one it was done, else each it may be.
  List<DateTime> get shownOn => switch (doneOn) {
    null => days,
    final day => [day],
  };
}

/// The tasks of the premises and their turns, the first to start first: those not done, and those
/// done lately. [reads] is false for whoever leads no section; [sections] are those the member
/// leads; [plans]: whether they plan the tasks, among [everySection], from the [fixedTasks] or under
/// a name they give. [invitable]: the sections where someone is told of a turn offered to them.
/// [meetingsLinked]: whether an administrator chose the calendar of the unit's meetings. [today] is
/// the day in Belgium.
typedef TasksPage = ({
  bool reads,
  bool plans,
  bool linked,
  bool calendarLinked,
  bool meetingsLinked,
  DateTime today,
  List<Section> sections,
  List<Section> everySection,
  List<Section> invitable,
  List<FixedTask> fixedTasks,
  List<Task> tasks,
  List<TaskTurn> turns,
});

/// The turns with a day in a period, and their tasks.
typedef PeriodTurns = ({List<Task> tasks, List<TaskTurn> turns});

/// A turn its section proposes by a link, as whoever opens the link reads it: [own] when the turn
/// is their section's; [sections] are the other sections they lead, for which they may take it
/// over, and [turns] those sections' turns to come, one of which they may give in return.
typedef TurnOffer = ({
  TaskTurn turn,
  bool own,
  List<Section> sections,
  List<TaskTurn> turns,
  List<Task> tasks,
});

/// The Google Calendar an administrator linked, which shows the bookings and the tasks; [due]: how
/// many changes it has yet to receive; [accessLost]: whether Google refuses the account's access.
class CalendarLink {
  const CalendarLink({
    required this.email,
    required this.calendarId,
    required this.calendarName,
    required this.linkedAt,
    required this.due,
    required this.accessLost,
  });

  factory CalendarLink.fromJson(Map<String, dynamic> j) => CalendarLink(
    email: j['email'] as String,
    calendarId: j['calendarId'] as String?,
    calendarName: j['calendarName'] as String,
    linkedAt: DateTime.fromMillisecondsSinceEpoch(j['linkedAt'] as int),
    due: j['due'] as int,
    accessLost: j['accessLost'] == true,
  );

  final String email;

  /// Null until an administrator chooses it, among those of [calendarName] the account has already.
  final String? calendarId;
  final String calendarName;
  final DateTime linkedAt;
  final int due;
  final bool accessLost;
}

/// A calendar the app made before in the account linked, by the day of its first event, null without
/// any.
typedef FoundCalendar = ({String id, DateTime? firstDay});

/// The Google account an administrator linked for the unit's meetings, and the calendar they chose
/// in it, whose name is null until they do; [accessLost]: whether Google refuses the account's access.
class MeetingsLink {
  const MeetingsLink({
    required this.email,
    required this.calendarId,
    required this.calendarName,
    required this.draftCalendarId,
    required this.draftCalendarName,
    required this.linkedAt,
    required this.accessLost,
    required this.writes,
    required this.due,
  });

  factory MeetingsLink.fromJson(Map<String, dynamic> j) => MeetingsLink(
    email: j['email'] as String,
    calendarId: j['calendarId'] as String?,
    calendarName: j['calendarName'] as String?,
    draftCalendarId: j['draftCalendarId'] as String?,
    draftCalendarName: j['draftCalendarName'] as String?,
    linkedAt: DateTime.fromMillisecondsSinceEpoch(j['linkedAt'] as int),
    accessLost: j['accessLost'] == true,
    // A page kept on the device since before the schedule has neither.
    writes: j['writes'] == true,
    due: j['due'] as int? ?? 0,
  );

  final String email;
  final String? calendarId;
  final String? calendarName;

  /// The calendar that holds the drafts of the schedule, null as its name while none is chosen.
  final String? draftCalendarId;
  final String? draftCalendarName;
  final DateTime linkedAt;
  final bool accessLost;

  /// Whether the account lets the app write the schedule in its calendar: not one linked when the
  /// app only read it.
  final bool writes;

  /// How many changes of the schedule the calendar has yet to receive.
  final int due;
}

/// A calendar an account reads.
typedef CalendarChoice = ({String id, String name});

/// A meeting of the unit, from [fromDay] to [toDay], both included; from [startsAt] to [endsAt]
/// (« 14:00 ») unless it takes whole days.
class Meeting {
  const Meeting({
    required this.title,
    required this.forLeaders,
    required this.souperOf,
    required this.fromDay,
    required this.toDay,
    required this.startsAt,
    required this.endsAt,
  });

  factory Meeting.fromJson(Map<String, dynamic> j) => Meeting(
    title: j['title'] as String?,
    forLeaders: j['forLeaders'] as bool,
    souperOf: switch (j['section']) {
      final Map<String, dynamic> s => (
        name: s['name'] as String,
        branch: Branch.values.byName(s['branch'] as String),
      ),
      _ => null,
    },
    fromDay: DateTime.parse(j['fromDay'] as String),
    toDay: DateTime.parse(j['toDay'] as String),
    startsAt: j['startsAt'] as String?,
    endsAt: j['endsAt'] as String?,
  );

  /// Null when Google Calendar has none.
  final String? title;

  /// For the animateurs, not the animés.
  final bool forLeaders;

  /// The section whose souper it is, if it is one.
  final ({String name, Branch branch})? souperOf;
  final DateTime fromDay;
  final DateTime toDay;
  final String? startsAt;
  final String? endsAt;

  bool isOn(DateTime day) => !day.isBefore(fromDay) && !day.isAfter(toDay);
}

/// Whether the member is of the unit staff, who reads the Attestations, whether their account is
/// linked to a member, whether the server sends e-mails, whether a Drive is linked to import
/// attestations to, and the years of expenses imported, the latest first.
typedef AttestationsModule = ({
  bool unitStaff,
  bool linked,
  bool mail,
  bool driveLinked,
  List<int> years,
});

/// A child's fiscal attestation for a [year] of expenses, and the member it goes to: the one the
/// unit staff chose for it, else the one its name finds, if any.
class Attestation {
  const Attestation({
    required this.id,
    required this.year,
    required this.number,
    required this.name,
    required this.birthDate,
    required this.person,
    required this.chosen,
    required this.emailTo,
    required this.emailsTyped,
    required this.sentAt,
    required this.sentTo,
  });

  factory Attestation.fromJson(Map<String, dynamic> j) {
    final person = j['person'] as Map<String, dynamic>?;
    return Attestation(
      id: j['id'] as int,
      year: j['year'] as int,
      number: j['number'] as String?,
      name: j['name'] as String,
      birthDate: j['birthDate'] == null
          ? null
          : DateTime.parse(j['birthDate'] as String),
      person: person == null
          ? null
          : (
              id: person['id'] as int,
              name: '${person['firstName']} ${person['lastName']}',
              sections: (person['sections'] as List).cast<String>(),
            ),
      chosen: j['chosen'] as bool,
      emailTo: (j['emailTo'] as List).cast<String>(),
      // Absent from a page kept on the device by an earlier version of the app.
      emailsTyped: j['emailsTyped'] == true,
      sentAt: j['sentAt'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(j['sentAt'] as int),
      sentTo: (j['sentTo'] as List?)?.cast<String>(),
    );
  }

  final int id;
  final int year;
  final String? number;

  /// As the attestation writes it: « Mowgli Jungle ».
  final String name;
  final DateTime? birthDate;
  final ({int id, String name, List<String> sections})? person;

  /// Whether the unit staff chose its [person] rather than its name finding them.
  final bool chosen;

  /// Whom its e-mail goes to: the addresses Desk gives for its [person], else those typed for it.
  final List<String> emailTo;

  /// Whether [emailTo] was typed by the unit staff, Desk giving no address.
  final bool emailsTyped;

  /// When it was last sent, and to whom.
  final DateTime? sentAt;
  final List<String>? sentTo;

  bool get sendable => emailTo.isNotEmpty;

  /// The child, as Desk names them, else as the attestation does.
  String get child => person?.name ?? (name.isEmpty ? 'Nom illisible' : name);
}

typedef AttestationEmail = ({
  List<String> to,
  String subject,
  String text,

  /// The name of the attestation's file in it.
  String attachment,
});

/// The module of the unit's councils (CU). [reads] is false for whoever leads no section; [writes]:
/// the unit staff and the administrators. [calendarFailed]: Google did not give the councils of the
/// meetings' calendar. [today] is the day in Belgium, [upcoming] the councils from it on, and
/// [years] the scout years, by their first year, to read those over in, the latest first.
typedef CuPage = ({
  bool reads,
  bool writes,
  bool linked,
  bool driveLinked,
  bool calendarFailed,
  DateTime today,
  List<Cu> upcoming,
  List<int> years,
});

/// A council of the unit, known by its [day].
class Cu {
  const Cu({
    required this.day,
    required this.title,
    required this.startsAt,
    required this.endsAt,
    required this.place,
    required this.inCalendar,
    required this.added,
    required this.agenda,
    required this.agendaPublished,
    required this.documents,
  });

  factory Cu.fromJson(Map<String, dynamic> j) => Cu(
    day: DateTime.parse(j['day'] as String),
    title: j['title'] as String?,
    startsAt: j['startsAt'] as String?,
    endsAt: j['endsAt'] as String?,
    place: j['place'] as String?,
    inCalendar: j['inCalendar'] as bool,
    added: j['added'] as bool,
    agenda: j['agenda'] as List?,
    agendaPublished: j['agendaPublished'] as bool,
    documents: [
      for (final d in j['documents'] as List)
        CuDocument.fromJson(d as Map<String, dynamic>),
    ],
  );

  final DateTime day;

  /// The meetings' calendar's for it; null for a council the calendar does not have.
  final String? title;

  /// « 20:00 »; null, as [endsAt], for one without hours.
  final String? startsAt;
  final String? endsAt;
  final String? place;
  final bool inCalendar;

  /// Whether the unit staff added it in the app.
  final bool added;

  /// For a `RichTextView`; null without one, and for whoever may not read it before it is published.
  final List<dynamic>? agenda;
  final bool agendaPublished;
  final List<CuDocument> documents;
}

/// A PDF imported for the council of [day].
class CuDocument {
  const CuDocument({
    required this.id,
    required this.day,
    required this.title,
    required this.readable,
  });

  factory CuDocument.fromJson(Map<String, dynamic> j) => CuDocument(
    id: j['id'] as int,
    day: DateTime.parse(j['day'] as String),
    title: j['title'] as String,
    readable: j['readable'] as bool,
  );

  final int id;
  final DateTime day;
  final String title;

  /// Whether the app read a text in it, for the search; not in a scan.
  final bool readable;
}

/// What a search found for the council of [day]: a [document], or its [agenda]. [excerpt] is the text
/// around the words found, piece by piece.
typedef CuFound = ({
  DateTime day,
  ({int id, String title})? document,
  List<dynamic>? agenda,
  List<({String text, bool found})> excerpt,
});

/// What an activity of the unit's schedule is.
enum ActivityKind {
  meeting('Réunion', oneDay: true),
  souper('Souper', oneDay: true),
  christmas('Veillée de Noël', oneDay: true),
  weekend('Weekend'),
  camp('Grand camp'),
  other('Autre');

  const ActivityKind(this.label, {this.oneDay = false});

  final String label;

  /// Whether it is planned on a single day.
  final bool oneDay;
}

/// A section an activity may be for. [usual]: one of animés, which an activity is for unless the
/// unit staff says otherwise. [led]: the member is one of its animateurs.
typedef ScheduleSection = ({
  int id,
  String name,
  Branch branch,
  bool usual,
  bool led,
});

/// Hours under a [name], to plan meetings with: « 14:00 », « 18:00 ».
typedef MeetingTemplate = ({
  int id,
  String name,
  String startsAt,
  String endsAt,
});

/// A council added in the CU, as the schedule shows it; without hours, [startsAt] and [endsAt]
/// are null.
typedef ScheduleCouncil = ({
  DateTime day,
  String? startsAt,
  String? endsAt,
  String? place,
});

/// The Google Calendar of the meetings as the schedule goes to it. [linked]: one is chosen;
/// [receives]: its account lets the app write there; [due]: how many changes it has yet to receive;
/// [failed]: Google did not let the app read what changed there.
typedef ScheduleAgenda = ({bool linked, bool receives, int due, bool failed});

/// The unit's schedule in the scout year that starts in [year], one of [years], the latest first.
/// [writes]: the unit staff and the administrators. [reads]: the animateurs, the Route and the unit
/// staff, who open an activity on what its sections plan of it. [today] is the day in Belgium.
/// [drafts]: what is planned in that year is a draft, until it is published. [beside]: what its
/// months show of the years beside it, the September after it and what goes on into its first.
typedef SchedulePage = ({
  bool writes,
  bool reads,
  DateTime today,
  int year,
  bool drafts,
  List<int> years,
  List<ScheduleSection> sections,
  List<MeetingTemplate> templates,
  List<ScheduleActivity> activities,
  List<ScheduleCouncil> councils,
  ({List<ScheduleActivity> activities, List<ScheduleCouncil> councils}) beside,
  ScheduleAgenda agenda,
});

/// An activity of the unit from [fromDay] to [toDay], for the sections [sectionIds], under the
/// [title] the Google Calendar of the meetings shows it by.
class ScheduleActivity {
  const ScheduleActivity({
    required this.id,
    required this.kind,
    required this.fromDay,
    required this.toDay,
    required this.startsAt,
    required this.endsAt,
    required this.title,
    required this.draft,
    required this.sectionIds,
    required this.explo,
    required this.camps,
  });

  factory ScheduleActivity.fromJson(Map<String, dynamic> j) => ScheduleActivity(
    id: j['id'] as int,
    kind: ActivityKind.values.byName(j['kind'] as String),
    fromDay: DateTime.parse(j['fromDay'] as String),
    toDay: DateTime.parse(j['toDay'] as String),
    startsAt: j['startsAt'] as String?,
    endsAt: j['endsAt'] as String?,
    title: j['title'] as String,
    // A page kept on the device since before the drafts has none.
    draft: j['draft'] == true,
    sectionIds: (j['sectionIds'] as List).cast<int>(),
    // A page kept on the device since before the schedule told of them has neither.
    explo: j['explo'] == true,
    camps: [
      for (final c
          in ((j['camps'] as List?) ?? const []).cast<Map<String, dynamic>>())
        (id: c['id'] as int, sectionIds: (c['sectionIds'] as List).cast<int>()),
    ],
  );

  final int id;
  final ActivityKind kind;
  final DateTime fromDay;
  final DateTime toDay;

  /// « 14:00 », on its first day; null, as [endsAt], for one of whole days.
  final String? startsAt;

  /// On its last day.
  final String? endsAt;
  final String title;

  /// Whether only the unit staff and the administrators read it, until its year is published.
  final bool draft;
  final List<int> sectionIds;

  /// Whether pionniers explore a section there; false for who does not read the explos.
  final bool explo;

  /// The camps of a weekend or a camp the member may open, each of some of its sections.
  final List<ScheduledCamp> camps;
}

/// The camp the sections [sectionIds] have of an activity of the schedule.
typedef ScheduledCamp = ({int id, List<int> sectionIds});

/// A pionnier who explores the section [sectionId] at an activity of the schedule.
typedef Explorer = ({int sectionId, String name, String? totem});

/// What the section [sectionId] plans of an activity of the schedule: its [camp], null until it
/// plans something. [leaders]: its animateurs, to put in charge.
typedef SectionPlan = ({
  int sectionId,
  List<CampLeader> leaders,
  CampPlanning? camp,
});

/// An activity of the schedule as its page shows it: who explores each of its [sections] there,
/// and what each of those the member plans for plans of it. [today] is the day in Belgium.
typedef ScheduleActivityPage = ({
  DateTime today,
  ScheduleActivity activity,
  List<CampSection> sections,
  List<Explorer> explorers,
  List<SectionPlan> plans,
});

/// A section that may organize a camp. [led]: by the member, whose own camps are of one such at least.
typedef CampSection = ({int id, String name, Branch branch, bool led});

/// The module of the camps in the scout year that starts in [year], one of [years], the latest
/// first. [reads] is false for whoever leads no section, and makes no camp; [decides]: the unit
/// staff and the administrators, who open every camp. [today] is the day in Belgium, and [camps]
/// those of that year the member organizes or takes part in, the first one first. [planned]: the
/// weekends and the camps the schedule has in it they have yet to make a camp of.
typedef CampsPage = ({
  bool reads,
  bool decides,
  bool linked,
  DateTime today,
  int year,
  List<int> years,
  List<CampSection> sections,
  List<Camp> camps,
  List<PlannedCamp> planned,
});

/// A weekend or a camp of the schedule, the activity [activityId], that those of its sections
/// the member plans for, [sectionIds], have no camp of yet.
typedef PlannedCamp = ({
  int activityId,
  String title,
  DateTime fromDay,
  DateTime toDay,
  List<int> sectionIds,
});

/// A camp the sections [sectionIds] organize, from [fromDay] to [toDay].
class Camp {
  const Camp({
    required this.id,
    required this.name,
    required this.place,
    required this.address,
    required this.fromDay,
    required this.toDay,
    required this.sectionIds,
    required this.scheduleActivityId,
    required this.organizes,
  });

  factory Camp.fromJson(Map<String, dynamic> j) => Camp(
    id: j['id'] as int,
    name: j['name'] as String,
    place: j['place'] as String?,
    address: j['address'] as String?,
    fromDay: DateTime.parse(j['fromDay'] as String),
    toDay: DateTime.parse(j['toDay'] as String),
    sectionIds: (j['sectionIds'] as List).cast<int>(),
    scheduleActivityId: j['scheduleActivityId'] as int?,
    organizes: j['organizes'] as bool,
  );

  final int id;
  final String name;
  final String? place;

  /// In full, as a map finds it.
  final String? address;
  final DateTime fromDay;
  final DateTime toDay;
  final List<int> sectionIds;

  /// The activity of the schedule it is what its sections plan of, whose days it keeps; null for
  /// a camp of its own.
  final int? scheduleActivityId;

  /// Whether the member plans it, rather than only takes part in it.
  final bool organizes;

  List<DateTime> get days => [
    for (
      var day = fromDay;
      !day.isAfter(toDay);
      day = DateTime(day.year, day.month, day.day + 1)
    )
      day,
  ];
}

/// An animateur of a camp's sections, to put in charge of an activity.
typedef CampLeader = ({int id, String name});

/// A timetable of a camp, copied onto the days chosen.
typedef CampDayType = ({int id, String name});

/// To the camp on its first day, or back on its last.
enum CampWay { outward, homeward }

/// [parents]: they drive the participants to the camp, or fetch them there.
enum CampJourneyMode { parents, train, coach }

/// What is settled of how the participants get to a camp or back; [meetsAt] is « 09:30 ».
typedef CampJourney = ({
  CampJourneyMode? mode,
  String? meetingPlace,
  String? meetsAt,
  String? note,
});

/// An element of the scout method, as the PASS of Les Scouts (« Plan d'Animation de Section
/// Scoute ») names the eight.
enum ScoutMethod {
  relationship('relationship'),
  action('action'),
  smallGroup('small_group'),
  discovery('discovery'),
  adherence('adherence'),
  symbolism('symbolism'),
  nature('nature'),
  community('community');

  const ScoutMethod(this.key);

  final String key;
}

/// What the educational ambition of Les Scouts wants a person to be, as their PASS names the seven.
enum ScoutAmbition {
  confident('confident'),
  sociable('sociable'),
  autonomous('autonomous'),
  inner('inner'),
  partner('partner'),
  critical('critical'),
  balanced('balanced');

  const ScoutAmbition(this.key);

  final String key;
}

/// A value of the scout law, as the PASS of Les Scouts names the eighteen.
enum ScoutValue {
  trust('trust'),
  welcome('welcome'),
  equity('equity'),
  fraternity('fraternity'),
  curiosity('curiosity'),
  commitment('commitment'),
  justice('justice'),
  optimism('optimism'),
  fulfilment('fulfilment'),
  solidarity('solidarity'),
  responsibility('responsibility'),
  loyalty('loyalty'),
  perseverance('perseverance'),
  respectForOthers('respect_for_others'),
  sharing('sharing'),
  selfRespect('self_respect'),
  service('service'),
  respectForNature('respect_for_nature');

  const ScoutValue(this.key);

  final String key;
}

/// A camp with all that is planned in it. [today] is the day in Belgium. [sections]: every section,
/// for the camp to be of others; [leaders]: the animateurs of its own, and [inCharge] those in
/// charge of it. [activities] holds those of its days and those of its [dayTypes], each by its
/// hour. [intentions]: what its organizers want for their scouts by its end, for a `RichTextView`.
/// [explorers]: the pionniers who explore its sections there, for a camp of the schedule. Whoever
/// only takes part in it reads the [journeys] and the activities published, without their details,
/// and none of the rest.
typedef CampPlanning = ({
  Camp camp,
  bool decides,
  DateTime today,
  List<CampSection> sections,
  Map<CampWay, CampJourney> journeys,
  List<dynamic>? intentions,
  List<CampLeader> leaders,
  List<CampLeader> inCharge,
  List<Explorer> explorers,
  List<SectionMember> participants,
  List<CampDayType> dayTypes,
  List<CampActivity> activities,
});

/// What is planned at [startsAt] on [day] of a camp, or in its day type [dayTypeId].
class CampActivity {
  const CampActivity({
    required this.id,
    required this.day,
    required this.dayTypeId,
    required this.title,
    required this.startsAt,
    required this.endsAt,
    required this.place,
    required this.description,
    required this.material,
    required this.method,
    required this.ambition,
    required this.values,
    required this.published,
    required this.leaders,
  });

  factory CampActivity.fromJson(Map<String, dynamic> j) => CampActivity(
    id: j['id'] as int,
    day: switch (j['day']) {
      final String day => DateTime.parse(day),
      _ => null,
    },
    dayTypeId: j['dayTypeId'] as int?,
    title: j['title'] as String,
    startsAt: j['startsAt'] as String,
    endsAt: j['endsAt'] as String?,
    place: j['place'] as String?,
    description: j['description'] as List?,
    material: j['material'] as String?,
    method: switch (j['method']) {
      final String key => ScoutMethod.values.firstWhere((m) => m.key == key),
      _ => null,
    },
    ambition: switch (j['ambition']) {
      final String key => ScoutAmbition.values.firstWhere((a) => a.key == key),
      _ => null,
    },
    values: [
      for (final key in (j['values'] as List).cast<String>())
        ScoutValue.values.firstWhere((v) => v.key == key),
    ],
    published: j['published'] as bool,
    leaders: [
      for (final l in (j['leaders'] as List).cast<Map<String, dynamic>>())
        (id: l['id'] as int, name: l['name'] as String),
    ],
  );

  final int id;

  /// Null for an activity of a day type, as [dayTypeId] is for one of a day.
  final DateTime? day;
  final int? dayTypeId;
  final String title;

  /// « 20:30 ».
  final String startsAt;

  /// Before [startsAt] when it ends after midnight; null for an activity without an end.
  final String? endsAt;
  final String? place;

  /// For a `RichTextView`.
  final List<dynamic>? description;
  final String? material;

  /// What of scouting its camp's PASS ties it to: a method, an ambition, each chosen or not, and as
  /// many values as its organizers want.
  final ScoutMethod? method;
  final ScoutAmbition? ambition;
  final List<ScoutValue> values;

  /// Whether the participants read its title and its hours; never in a day type.
  final bool published;

  /// The animateurs in charge.
  final List<CampLeader> leaders;
}

/// Where an explo stands: [done] once the last of its meetings is over, [undated] once the
/// schedule holds none of its meetings any more.
enum ExploState { planned, done, undated }

/// A section that takes pionniers in. [led]: the member is one of its animateurs.
typedef ExploHost = ({int id, String name, Branch branch, bool led});

/// An activity of the schedule a pionnier explores a section at; [activityId] is null once it
/// left the schedule, where it stays as it was.
typedef ExploMeeting = ({
  int? activityId,
  DateTime fromDay,
  DateTime toDay,
  String? startsAt,
  String? endsAt,
  String title,
});

/// What the section wrote of an explo, [by] one of its animateurs.
typedef ExploFeedback = ({String text, String? by, DateTime on});

/// The explo of the pionnier [personId] in the section [sectionId], during a scout year. [canPlan]:
/// the member sends the pionnier to its activities; [canEvaluate]: they write its [feedback], which is null for who may not read it
/// even once [evaluated].
typedef Explo = ({
  int id,
  int personId,
  int sectionId,
  ExploState state,
  List<ExploMeeting> meetings,
  bool canPlan,
  bool canEvaluate,
  bool evaluated,
  ExploFeedback? feedback,
});

/// A pionnier, the [year] they are in at the pionniers, null when it is not known, and what they
/// have yet to explore: whole branches first, then sections.
typedef ExploPionnier = ({
  int id,
  String name,
  String? totem,
  int? year,
  List<Branch> missingBranches,
  List<int> missingSectionIds,
});

/// A section of pionniers. [plans]: the member plans the explos of its pionniers.
typedef ExploPoste = ({
  int id,
  String name,
  bool plans,
  List<ExploPionnier> pionniers,
});

/// A meeting, a weekend or a camp of the schedule pionniers may explore those of [sectionIds] at.
typedef ExploActivity = ({
  int id,
  DateTime fromDay,
  DateTime toDay,
  String? startsAt,
  String? endsAt,
  String title,
  List<int> sectionIds,
});

/// The module of the explos. [reads] is false for whoever leads no section. [today] is the day in
/// Belgium; [activities] are there for who plans.
typedef ExplosPage = ({
  bool reads,
  bool linked,
  DateTime today,
  List<ExploHost> hosts,
  List<ExploPoste> postes,
  List<Explo> explos,
  List<ExploActivity> activities,
});

/// The paths Les Scouts lay out: the animateurs', and the unit staff's own.
enum TrainingTrack {
  leader('leader'),
  unit('unit');

  const TrainingTrack(this.key);

  final String key;
}

/// What a step of a training is (Les Scouts). An animateur's path starts with a T1, with the
/// pi-days of a pionnier or with an equivalence to the brevet; the unit staff's is a « Bon to go »
/// day, the JANU and the relais. The bûchettes end both; [other] is a training outside them.
enum TrainingKind {
  t1('t1'),
  piDays('pi_days'),
  equivalence('equivalence'),
  t2('t2'),
  t3('t3'),
  tu('tu'),
  camp('camp'),
  brevet('brevet'),
  bonToGo('bon_to_go'),
  janu('janu'),
  relais('relais'),
  buchettes('buchettes'),
  other('other');

  const TrainingKind(this.key);

  final String key;

  /// Whether it is how an animateur's path starts.
  bool get starts => this == t1 || this == piDays || this == equivalence;

  /// Noted once for a member, as any of [starts] is.
  bool get once =>
      starts || const {t2, t3, brevet, bonToGo, buchettes}.contains(this);

  /// The path it is a step of; null for what is of both or of none.
  TrainingTrack? get track => switch (this) {
    bonToGo || janu || relais => TrainingTrack.unit,
    buchettes || other => null,
    _ => TrainingTrack.leader,
  };
}

/// What a path still lacks. [secondCamp]: after one camp shorter than the 10 days that are enough.
/// [more]: a second JANU or two relais beyond the four, [moreRelais] once one of the two is done.
enum TrainingGap {
  t1('t1'),
  t2('t2'),
  t3('t3'),
  tu('tu'),
  camp('camp'),
  secondCamp('second_camp'),
  bonToGo('bon_to_go'),
  janu('janu'),
  relais('relais'),
  more('more'),
  moreRelais('more_relais');

  const TrainingGap(this.key);

  final String key;
}

/// A step noted for a member: [day] is the first day of a training, or the day the brevet or the
/// bûchettes were received. [days]: how long a camp lasted; [title]: what a training outside the
/// path was.
class TrainingStep {
  const TrainingStep({
    required this.id,
    required this.kind,
    required this.day,
    required this.days,
    required this.title,
  });

  factory TrainingStep.fromJson(Map<String, dynamic> j) => TrainingStep(
    id: j['id'] as int,
    kind: TrainingKind.values.firstWhere((k) => k.key == j['kind']),
    day: DateTime.parse(j['day'] as String),
    days: j['days'] as int?,
    title: j['title'] as String?,
  );

  final int id;
  final TrainingKind kind;
  final DateTime day;
  final int? days;
  final String? title;
}

/// Where a path stands today: what it still lacks ([missing]), the day the brevet asks for it
/// whole ([brevetBy], null before it starts, after an equivalence and for the unit staff's) and the
/// day it was ([completedOn]).
typedef TrainingPath = ({
  TrainingTrack track,
  List<TrainingGap> missing,
  DateTime? brevetBy,
  DateTime? completedOn,
});

/// The training of a member: the [steps] noted, by date, those to come too, and their [paths]:
/// that of what they are this year, and the other one once a step of it is noted. [canWrite]: the
/// member who reads notes these steps.
typedef Training = ({
  int id,
  String name,
  String? totem,
  String? cubTotem,
  bool canWrite,
  List<TrainingStep> steps,
  List<TrainingPath> paths,
});

/// The pi-days of a pionnier, the step [id] of the member [personId].
typedef PiDays = ({
  int id,
  int personId,
  String name,
  String? totem,
  DateTime day,
});

/// The pi-days of a section of pionniers. [notes]: the member notes them, for one of [pionniers],
/// those who have none yet.
typedef SectionPiDays = ({
  bool notes,
  List<PiDays> noted,
  List<({int id, String name, String? totem})> pionniers,
});

/// A section and its animateurs, by their ids among the trainings, who follow the path [track]:
/// first [inChargeIds], those of them who lead it. [piDays] for the pionniers alone.
typedef TrainingSection = ({
  int id,
  String name,
  TrainingTrack track,
  List<int> leaderIds,
  List<int> inChargeIds,
  SectionPiDays? piDays,
});

/// The module of the trainings. [reads] is false for whoever leads no section. [today] is the day
/// in Belgium, and [me] the member's own path among [people], if they have one.
typedef TrainingsPage = ({
  bool reads,
  bool linked,
  DateTime today,
  int? me,
  List<TrainingSection> sections,
  List<Training> people,
});

/// What the server told the member, and the page it opens. [toDo]: what it asks for is still to
/// do, and it stays in the list [until] that.
typedef AppNotification = ({
  int id,
  String title,
  String body,
  String url,
  DateTime at,
  bool read,
  bool toDo,
  String? until,
});

typedef DebtLine = ({
  DateTime date,
  int amount,
  String description,
  String activity,
});

/// Where the member stands with a section, over the scout years: what they still owe it ([due]) and
/// what it still owes them ([owed]). [balance]: what they owe, once each makes up for the other, or
/// below zero what they are owed. To pay it into [account] in the name of [name], [qr] is the text of
/// the payment QR code; both null when they owe nothing or the section has no such account.
typedef Debt = ({
  Section section,
  String name,
  List<DebtLine> due,
  List<DebtLine> owed,
  int balance,
  ({String holder, String iban})? account,
  String? qr,
});

/// A kind of notification, as the server words it, and whether the member's devices show it.
typedef NotificationType = ({
  String id,
  String group,
  String title,
  String detail,
  bool on,
});
