import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/search.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../search_field.dart';
import '../shell.dart';
import 'invites_part.dart';

enum _Shown {
  all('Tous'),
  inactive('Ni animateur, ni Route, ni staff d’unité');

  const _Shown(this.label);

  final String label;

  bool shows(Member m) => switch (this) {
    all => true,
    inactive => !m.active,
  };
}

/// The member an account is linked to, by their sections.
String sectionsText(Member m) => m.personId == null
    ? 'Relié à aucun membre'
    : m.sections.isEmpty
    ? 'Dans aucune section'
    : m.sections.join(', ');

/// The accounts, and the invites that have yet to open one.
class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key});

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> with ReloadsWhenBack {
  Accounts? _accounts;
  var _invites = <Invite>[];
  Object? _error;
  var _shown = _Shown.all;

  /// The invites in place of the accounts.
  var _showsInvites = false;
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  void reload() => _load();

  Future<void> _load() async {
    try {
      final app = context.readApp;
      final got = await app.accounts();
      final invites = await app.invites();
      if (!mounted) return;
      setState(() {
        _accounts = got;
        _invites = invites;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _open(Member m) async {
    await context.push('/admin/users/${m.user.id}');
    await _load();
  }

  bool _found(Member m) => matches(
    [
      m.user.name,
      m.user.email,
      ?m.user.googleEmail,
      ?m.personName,
      ?m.totem,
      ?m.cubTotem,
    ].join(' '),
    _search.text,
  );

  @override
  Widget build(BuildContext context) {
    final accounts = _accounts;
    if (accounts == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : PageBody(children: [Text(errorText(_error!))]);
    }
    final theme = Theme.of(context);
    final me = context.app.user!.id;
    final members = accounts.members;
    final shown = [
      for (final m in members)
        if (_shown.shows(m) && _found(m)) m,
    ];
    final invites = [
      for (final i in _invites)
        if (matches('${i.personName ?? ''} ${i.code}', _search.text)) i,
    ];
    return RefreshIndicator(
      onRefresh: _load,
      child: PageBody(
        children: [
          InviteButtons(onChanged: _load),
          const SizedBox(height: 16),
          SearchField(
            _search,
            label: 'Rechercher un utilisateur',
            onChanged: () => setState(() {}),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in _Shown.values)
                ChoiceChip(
                  label: Text('${s.label} (${members.where(s.shows).length})'),
                  selected: !_showsInvites && s == _shown,
                  onSelected: (_) => setState(() {
                    _shown = s;
                    _showsInvites = false;
                  }),
                ),
              ChoiceChip(
                label: Text('Invitations (${_invites.length})'),
                selected: _showsInvites,
                onSelected: (_) => setState(() => _showsInvites = true),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_showsInvites) ...[
            const Align(
              alignment: Alignment.centerLeft,
              child: InviteEmailButton(),
            ),
            if (_invites.isNotEmpty && invites.isEmpty)
              const Text('Aucune invitation ne correspond.')
            else
              InvitesList(invites: invites, onChanged: _load),
          ] else ...[
            if (_shown == _Shown.inactive)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(switch (accounts.deskImportedAt) {
                  final at? =>
                    'D’après l’import Desk du ${frDate(at)}, avec les comptes reliés à aucun membre.',
                  null => 'Aucun membre n’a encore été importé de Desk.',
                }, style: theme.textTheme.bodySmall),
              ),
            if (shown.isEmpty) const Text('Aucun utilisateur ne correspond.'),
            for (final m in shown)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                minTileHeight: 48,
                minVerticalPadding: 4,
                title: Text(
                  m.user.id == me ? '${m.user.name} (toi)' : m.user.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge,
                ),
                subtitle: Text(
                  [
                    if (m.user.isAdmin) 'Administrateur',
                    if (!m.user.signsIn) 'Créé d’avance',
                    sectionsText(m),
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => _open(m),
              ),
          ],
        ],
      ),
    );
  }
}
