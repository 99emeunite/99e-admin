import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../messages.dart';
import '../scope.dart';
import '../shell.dart';

enum _Action { admin, resetPassword, delete }

class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key});

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  List<Member>? _members;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final members = await context.readApp.members();
      if (!mounted) return;
      setState(() {
        _members = members;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _act(User user, _Action action) async {
    final app = context.readApp;
    try {
      switch (action) {
        case _Action.admin:
          await app.setAdmin(user.id, !user.isAdmin);
        case _Action.resetPassword:
          if (!await confirm(
            context,
            title: 'Nouveau mot de passe pour ${user.name} ?',
            message:
                'Son mot de passe actuel ne marchera plus et ses appareils seront déconnectés.',
            action: 'Générer',
          )) {
            return;
          }
          final password = await app.resetPassword(user.id);
          if (!mounted) return;
          await showSecret(
            context,
            title: 'Mot de passe temporaire',
            message:
                'Transmettez-le à ${user.name}, qui le changera dans « Mon compte ».',
            secret: password,
          );
        case _Action.delete:
          if (!mounted ||
              !await confirm(
                context,
                title: 'Supprimer le compte de ${user.name} ?',
                message:
                    'Cette personne ne pourra plus se connecter. Pour revenir, il lui faudra une nouvelle invitation.',
                action: 'Supprimer',
              )) {
            return;
          }
          await app.deleteMember(user.id);
      }
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  /// The server refuses an account a second member, so its old link goes first.
  Future<void> _link(Member m) async {
    final app = context.readApp;
    try {
      final people = await app.people();
      if (!mounted) return;
      final chosen = await showDialog<_LinkChoice>(
        context: context,
        builder: (_) => _PersonPicker(member: m, people: people),
      );
      if (chosen == null) return;
      if (m.personId case final old?) await app.linkPerson(old, null);
      if (chosen case _Link(:final person)) {
        await app.linkPerson(person.id, m.user.id);
      }
      await _load();
    } catch (e) {
      if (!mounted) return;
      showError(context, e);
      // The old link may be gone already.
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final members = _members;
    if (members == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : PageBody(children: [Text(errorText(_error!))]);
    }
    final me = context.app.user!.id;
    return RefreshIndicator(
      onRefresh: _load,
      child: PageBody(
        children: [
          Text(
            '${members.length} utilisateur${members.length > 1 ? 's' : ''}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          for (final m in members)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                m.user.id == me ? '${m.user.name} (vous)' : m.user.name,
              ),
              subtitle: Text(
                [
                  m.personName == null
                      ? 'Relié à aucun membre'
                      : 'Membre ${m.personName}',
                  [
                    m.user.email,
                    if (m.user.isAdmin) 'administrateur',
                    if (m.user.googleEmail != null) 'Google',
                    'depuis le ${frDate(m.createdAt)}',
                  ].join(' · '),
                ].join('\n'),
              ),
              onTap: () => _link(m),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (m.user.id != me)
                    PopupMenuButton<_Action>(
                      tooltip: 'Actions',
                      onSelected: (a) => _act(m.user, a),
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: _Action.admin,
                          child: Text(
                            m.user.isAdmin
                                ? 'Retirer les droits d’administrateur'
                                : 'Rendre administrateur',
                          ),
                        ),
                        const PopupMenuItem(
                          value: _Action.resetPassword,
                          child: Text('Mot de passe temporaire'),
                        ),
                        const PopupMenuItem(
                          value: _Action.delete,
                          child: Text('Supprimer le compte'),
                        ),
                      ],
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

sealed class _LinkChoice {}

class _Link extends _LinkChoice {
  _Link(this.person);

  final PersonSummary person;
}

class _Unlink extends _LinkChoice {}

/// The members not linked to another account, those with the account's e-mail first.
class _PersonPicker extends StatefulWidget {
  const _PersonPicker({required this.member, required this.people});

  final Member member;
  final List<PersonSummary> people;

  @override
  State<_PersonPicker> createState() => _PersonPickerState();
}

class _PersonPickerState extends State<_PersonPicker> {
  var _query = '';

  String _plain(String s) => s
      .toLowerCase()
      .replaceAll(RegExp('[àâä]'), 'a')
      .replaceAll(RegExp('[éèêë]'), 'e')
      .replaceAll(RegExp('[îï]'), 'i')
      .replaceAll(RegExp('[ôö]'), 'o')
      .replaceAll(RegExp('[ùûü]'), 'u')
      .replaceAll('ç', 'c');

  bool _sameEmail(PersonSummary p) =>
      p.email?.toLowerCase() == widget.member.user.email.toLowerCase();

  @override
  Widget build(BuildContext context) {
    final m = widget.member;
    final query = _plain(_query.trim());
    final free = [
      for (final p in widget.people)
        if ((p.userId == null || p.userId == m.user.id) &&
            _plain('${p.name} ${p.totem ?? ''}').contains(query))
          p,
    ]..sort((a, b) => (_sameEmail(a) ? 0 : 1) - (_sameEmail(b) ? 0 : 1));
    return AlertDialog(
      title: Text('Relier ${m.user.name} à un membre'),
      content: SizedBox(
        width: 400,
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              m.personName == null
                  ? 'Ce compte n’est relié à aucun membre, la Compta ne sait donc pas quelle section est la sienne.'
                  : 'Relié à ${m.personName}.',
            ),
            const SizedBox(height: 8),
            TextField(
              decoration: const InputDecoration(
                labelText: 'Rechercher',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            Expanded(
              child: free.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.only(top: 16),
                      child: Text('Aucun membre libre ne correspond.'),
                    )
                  : ListView(
                      children: [
                        for (final p in free)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            selected: p.id == m.personId,
                            title: Text(
                              p.totem == null
                                  ? p.name
                                  : '${p.name} · ${p.totem}',
                            ),
                            subtitle: Text(
                              [
                                if (_sameEmail(p)) 'Même adresse e-mail',
                                ...p.sections,
                              ].join(' · '),
                            ),
                            trailing: p.id == m.personId
                                ? const Icon(Icons.check)
                                : null,
                            onTap: () => Navigator.pop(context, _Link(p)),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
      actions: [
        if (m.personId != null)
          TextButton(
            onPressed: () => Navigator.pop(context, _Unlink()),
            child: const Text('Délier'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
      ],
    );
  }
}
