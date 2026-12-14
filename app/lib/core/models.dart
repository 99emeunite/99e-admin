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
  const Member({required this.user, required this.createdAt});

  factory Member.fromJson(Map<String, dynamic> j) => Member(
    user: User.fromJson(j),
    createdAt: DateTime.fromMillisecondsSinceEpoch(j['createdAt'] as int),
  );

  final User user;
  final DateTime createdAt;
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
/// (github.com/lesscouts/template-unite, images/logos); the route and the unit staff take the
/// app's own.
enum Branch {
  baladins('Baladins', 'assets/logos/baladins.png'),
  louveteaux('Louveteaux', 'assets/logos/louveteaux.png'),
  eclaireurs('Éclaireurs', 'assets/logos/eclaireurs.png'),
  pionniers('Pionniers', 'assets/logos/pionniers.png'),
  route('Route', 'assets/logos/unite.png'),
  staff('Staff d’unité', 'assets/logos/unite.png');

  const Branch(this.label, this.logo);

  final String label;
  final String logo;
}

class Section {
  const Section({required this.id, required this.name, required this.branch});

  factory Section.fromJson(Map<String, dynamic> j) => Section(
    id: j['id'] as int,
    name: j['name'] as String,
    branch: Branch.values.byName(j['branch'] as String),
  );

  final int id;
  final String name;
  final Branch branch;
}
