import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../messages.dart';
import '../scope.dart';
import '../shell.dart';

enum _Action { admin, resetPassword, delete }

class MembersScreen extends StatefulWidget {
  const MembersScreen({super.key});

  @override
  State<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends State<MembersScreen> {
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
            '${members.length} membre${members.length > 1 ? 's' : ''}',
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
                  m.user.email,
                  if (m.user.isAdmin) 'administrateur',
                  if (m.user.googleEmail != null) 'Google',
                  'depuis le ${frDate(m.createdAt)}',
                ].join(' · '),
              ),
              trailing: m.user.id == me
                  ? null
                  : PopupMenuButton<_Action>(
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
            ),
        ],
      ),
    );
  }
}
