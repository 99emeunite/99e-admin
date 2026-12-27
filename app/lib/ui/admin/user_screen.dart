import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../detail_row.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../person_picker.dart';
import '../scope.dart';
import '../shell.dart';
import 'users_screen.dart';

/// An account's details, the member it is linked to, and what an administrator changes of it: on
/// their own, only that member.
class UserScreen extends StatefulWidget {
  const UserScreen({super.key, required this.userId});

  final int userId;

  @override
  State<UserScreen> createState() => _UserScreenState();
}

class _UserScreenState extends State<UserScreen> with ReloadsWhenBack {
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
      final (:members, deskImportedAt: _) = await context.readApp.accounts();
      if (!mounted) return;
      setState(() {
        _members = members;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _setAdmin(User user) async {
    try {
      await context.readApp.setAdmin(user.id, !user.isAdmin);
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _impersonate(User user) async {
    if (!await confirm(
      context,
      title: 'Ouvrir le compte de ${user.name} ?',
      message:
          'Vous verrez 99e Admin comme cette personne, avec ses droits. Ce que vous y ferez sera enregistré à son nom.',
      action: 'Ouvrir son compte',
    )) {
      return;
    }
    if (!mounted) return;
    final router = GoRouter.of(context);
    try {
      await context.readApp.impersonate(user.id);
      router.go('/');
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _resetPassword(User user) async {
    if (!await confirm(
      context,
      title: 'Nouveau mot de passe pour ${user.name} ?',
      message:
          'Son mot de passe actuel ne marchera plus et ses appareils seront déconnectés.',
      action: 'Générer',
    )) {
      return;
    }
    if (!mounted) return;
    try {
      final password = await context.readApp.resetPassword(user.id);
      if (!mounted) return;
      await showSecret(
        context,
        title: 'Mot de passe temporaire',
        message:
            'Transmettez-le à ${user.name}, qui le changera dans « Mon compte ».',
        secret: password,
      );
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _delete(User user) async {
    if (!await confirm(
      context,
      title: 'Supprimer le compte de ${user.name} ?',
      message:
          'Cette personne ne pourra plus se connecter. Pour revenir, il lui faudra une nouvelle invitation.',
      action: 'Supprimer',
    )) {
      return;
    }
    if (!mounted) return;
    try {
      await context.readApp.deleteMember(user.id);
      if (mounted) context.pop();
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

  Future<void> _openPerson(int personId) async {
    await context.push('/members/people/$personId');
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final members = _members;
    final found = members?.where((m) => m.user.id == widget.userId).firstOrNull;
    return Scaffold(
      appBar: PageBar(title: Text(found?.user.name ?? '')),
      body: members == null
          ? _error == null
                ? const Center(child: CircularProgressIndicator())
                : PageBody(children: [Text(errorText(_error!))])
          : RefreshIndicator(
              onRefresh: _load,
              child: PageBody(
                children: found == null
                    ? const [Text('Ce compte n’existe plus.')]
                    : _details(found),
              ),
            ),
    );
  }

  List<Widget> _details(Member m) {
    final user = m.user;
    final signIns = [
      if (user.hasPassword) 'un mot de passe',
      if (user.googleEmail case final google?) 'Google ($google)',
    ];
    return [
      DetailRow(DuoIcons.envelopeSimple, user.email, copy: true),
      if (user.isAdmin) const DetailRow(DuoIcons.shieldCheck, 'Administrateur'),
      DetailRow(DuoIcons.lock, 'Se connecte avec ${signIns.join(' ou ')}'),
      DetailRow(
        DuoIcons.calendarBlank,
        'Compte créé le ${frDate(m.createdAt)}',
      ),
      const Divider(),
      Text('Membre', style: Theme.of(context).textTheme.titleSmall),
      if (m.personId case final personId?)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const DuoIcon(DuoIcons.user),
          title: Text(m.personName!),
          subtitle: Text(sectionsText(m)),
          trailing: const Icon(LineIcons.caretRight),
          onTap: () => _openPerson(personId),
        )
      else
        Text(sectionsText(m)),
      const SizedBox(height: 16),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          OutlinedButton(
            onPressed: () => _link(m),
            child: Text(
              m.personId == null ? 'Relier à un membre' : 'Changer de membre',
            ),
          ),
          if (user.id != context.app.user!.id) ...[
            if (!context.app.impersonating)
              OutlinedButton(
                onPressed: () => _impersonate(user),
                child: const Text('Se connecter à sa place'),
              ),
            OutlinedButton(
              onPressed: () => _setAdmin(user),
              child: Text(
                user.isAdmin
                    ? 'Retirer les droits d’administrateur'
                    : 'Rendre administrateur',
              ),
            ),
            OutlinedButton(
              onPressed: () => _resetPassword(user),
              child: const Text('Mot de passe temporaire'),
            ),
            OutlinedButton(
              onPressed: () => _delete(user),
              child: const Text('Supprimer le compte'),
            ),
          ],
        ],
      ),
    ];
  }
}
