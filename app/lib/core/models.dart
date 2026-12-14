class User {
  const User({
    required this.id,
    required this.email,
    required this.name,
    required this.isAdmin,
    required this.hasPassword,
    this.googleEmail,
  });

  factory User.fromJson(Map<String, dynamic> j) => User(
    id: j['id'] as int,
    email: j['email'] as String,
    name: j['name'] as String,
    isAdmin: j['isAdmin'] == true,
    hasPassword: j['hasPassword'] == true,
    googleEmail: j['googleEmail'] as String?,
  );

  final int id;
  final String email;
  final String name;
  final bool isAdmin;
  final bool hasPassword;

  /// The Google account linked to this one, null when none is.
  final String? googleEmail;

  Map<String, dynamic> toJson() => {
    'id': id,
    'email': email,
    'name': name,
    'isAdmin': isAdmin,
    'hasPassword': hasPassword,
    'googleEmail': googleEmail,
  };
}

/// A member as the administration lists them.
class Member {
  const Member({required this.user, required this.createdAt, this.personId});

  factory Member.fromJson(Map<String, dynamic> j) => Member(
    user: User.fromJson(j),
    createdAt: DateTime.fromMillisecondsSinceEpoch(j['createdAt'] as int),
    personId: j['personId'] as int?,
  );

  final User user;
  final DateTime createdAt;

  /// The member from Desk this account is linked to.
  final int? personId;
}

class Invite {
  const Invite({
    required this.code,
    required this.expiresAt,
    this.usedAt,
    this.usedBy,
  });

  factory Invite.fromJson(Map<String, dynamic> j) => Invite(
    code: j['code'] as String,
    expiresAt: DateTime.fromMillisecondsSinceEpoch(j['expiresAt'] as int),
    usedAt: j['usedAt'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(j['usedAt'] as int),
    usedBy: j['usedBy'] as String?,
  );

  final String code;
  final DateTime expiresAt;
  final DateTime? usedAt;

  /// The name of the member who used it.
  final String? usedBy;

  bool get used => usedAt != null;
  bool expiredAt(DateTime now) => !used && expiresAt.isBefore(now);

  String get spaced => spacedCode(code);
}

/// An invite code as it is read aloud or written down: two groups of five.
String spacedCode(String code) =>
    code.length == 10 ? '${code.substring(0, 5)} ${code.substring(5)}' : code;

/// The four logos of the youth branches come from Les Scouts' unit template
/// (github.com/lesscouts/template-unite, images/logos); the route, the Iama and the unit staff take
/// the app's own.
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

/// A member of the unit, as Desk lists them; some have an account ([user]).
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
    this.totem,
    this.userId,
    this.userName,
    this.functions = const [],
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
      totem: j['totem'] as String?,
      userId: user?['id'] as int?,
      userName: user?['name'] as String?,
      functions: [for (final f in j['functions'] as List) f as String],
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
  final String? totem;
  final int? userId;
  final String? userName;

  /// In the section listed.
  final List<String> functions;

  String get name => '$firstName $lastName';
}

/// What a Desk import does, or would do.
class DeskImport {
  const DeskImport({
    required this.people,
    required this.added,
    required this.removed,
    required this.sections,
  });

  factory DeskImport.fromJson(Map<String, dynamic> j) => DeskImport(
    people: j['people'] as int,
    added: j['added'] as int,
    removed: j['removed'] as int,
    sections: [
      for (final s in (j['sections'] as List).cast<Map<String, dynamic>>())
        (
          name: s['name'] as String,
          branch: Branch.values.byName(s['branch'] as String),
          members: s['members'] as int,
          state: DeskSectionState.values.byName(s['state'] as String),
        ),
    ],
  );

  final int people;
  final int added;

  /// No longer in Desk: out of the registry.
  final int removed;
  final List<
    ({String name, Branch branch, int members, DeskSectionState state})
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
