import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';
import '../person_picker.dart';

enum _Action { admin, resetPassword, delete }

class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key});

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> with ReloadsWhenBack {
  List<Member>? _members;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void reload() => _load();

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
      final chosen = await showDialog<PersonChoice>(
        context: context,
        builder: (_) => PersonPicker(
          title: 'Relier ${m.user.name} à un membre',
          intro: m.personName == null
              ? 'Ce compte n’est relié à aucun membre, la Compta ne sait donc pas quelle section est la sienne.'
              : 'Relié à ${m.personName}.',
          people: [
            for (final p in people)
              if (p.userId == null || p.userId == m.user.id) p,
          ],
          email: m.user.email,
          selectedId: m.personId,
          noPerson: m.personId == null ? null : 'Délier',
        ),
      );
      if (chosen == null) return;
      if (m.personId case final old?) await app.linkPerson(old, null);
      if (chosen case PickedPerson(:final person)) {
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
                      icon: const Icon(LineIcons.dotsThreeVertical),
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
