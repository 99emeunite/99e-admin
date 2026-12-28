import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../data/app_state.dart';
import '../dialogs.dart';
import '../email_template.dart';
import '../icons.dart';
import '../messages.dart';
import '../person_picker.dart';
import '../scope.dart';
import 'invite_many_dialog.dart';

/// Invites one animateur, or several at once.
class InviteButtons extends StatefulWidget {
  const InviteButtons({super.key, required this.onChanged});

  /// Reads the invites again.
  final Future<void> Function() onChanged;

  @override
  State<InviteButtons> createState() => _InviteButtonsState();
}

class _InviteButtonsState extends State<InviteButtons> {
  var _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      await widget.onChanged();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _create() => _run(() async {
    final app = context.readApp;
    final people = await app.people();
    if (!mounted) return;
    final chosen = await showDialog<PersonChoice>(
      context: context,
      builder: (_) => PersonPicker(
        title: 'Nouvelle invitation',
        intro:
            'Choisis l’animateur à inviter : le compte ouvert avec ce code sera relié à sa fiche de membre. Il reçoit le code par e-mail, si Desk donne son adresse et si ce serveur envoie des e-mails.',
        people: [
          for (final p in people)
            if (p.leader && p.userId == null) p,
        ],
        noPerson: 'Sans membre',
      ),
    );
    if (chosen == null) return;
    final person = switch (chosen) {
      PickedPerson(:final person) => person,
      NoPerson() => null,
    };
    final invite = await app.createInvite(personId: person?.id);
    if (!mounted) return;
    await showInvite(context, invite, name: person?.name, email: person?.email);
  });

  void _createMany() => _run(() async {
    final people = await context.readApp.people();
    if (!mounted) return;
    final waiting = [
      for (final p in people)
        if (p.leader && p.userId == null && !p.invited) p,
    ];
    if (waiting.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Tous les animateurs ont un compte ou une invitation en cours.',
          ),
        ),
      );
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (_) => InviteManyDialog(people: waiting),
    );
  });

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      FilledButton.icon(
        onPressed: _busy ? null : _create,
        icon: const Icon(LineIcons.plus),
        label: const Text('Nouvelle invitation'),
      ),
      OutlinedButton.icon(
        onPressed: _busy ? null : _createMany,
        icon: const DuoIcon(DuoIcons.usersThree),
        label: const Text('Inviter plusieurs animateurs'),
      ),
    ],
  );
}

/// The e-mail an invited animateur receives, for an administrator to change it.
class InviteEmailButton extends StatelessWidget {
  const InviteEmailButton({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.readApp;
    return TextButton.icon(
      onPressed: () => editEmailTemplate(
        context,
        title: 'Texte de l’e-mail',
        load: app.inviteTemplate,
        save: app.setInviteTemplate,
        note: '{lien} doit rester dans le message.',
        fields: const [
          ('prénom', 'le prénom de l’animateur invité'),
          ('nom', 'son nom'),
          ('lien', 'le lien qui ouvre la création du compte, code déjà rempli'),
          ('code', 'le code d’invitation'),
          ('date limite', 'le dernier jour où l’invitation est valable'),
        ],
      ),
      icon: const DuoIcon(DuoIcons.pencilSimple),
      label: const Text('Modifier l’e-mail'),
    );
  }
}

/// The [invites], each with what an administrator does with it until it is used.
class InvitesList extends StatefulWidget {
  const InvitesList({
    super.key,
    required this.invites,
    required this.onChanged,
  });

  final List<Invite> invites;

  /// Reads the invites again.
  final Future<void> Function() onChanged;

  @override
  State<InvitesList> createState() => _InvitesListState();
}

class _InvitesListState extends State<InvitesList> {
  var _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      await widget.onChanged();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _send(Invite invite) => _run(() async {
    final to = await context.readApp.sendInvite(invite.code);
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Invitation envoyée à $to.')));
  });

  String _state(Invite i, DateTime now) {
    if (i.used) {
      return 'Utilisé par ${i.usedBy ?? 'un compte supprimé'} le ${frDate(i.usedAt!)}';
    }
    if (i.expiredAt(now)) return 'Expiré le ${frDate(i.expiresAt)}';
    return 'Valable jusqu’au ${frDate(i.expiresAt)}';
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final app = context.readApp;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.invites.isEmpty)
          const Text('Aucune invitation pour l’instant.'),
        for (final i in widget.invites)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              i.spaced,
              style: const TextStyle(fontFamily: 'monospace'),
            ),
            subtitle: Text(
              [
                if (i.personName case final name?) 'Pour $name',
                _state(i, now),
                if (!i.used)
                  if (i.emailedAt case final at?)
                    'E-mail envoyé le ${frDate(at)}',
              ].join('\n'),
            ),
            trailing: i.used
                ? null
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Copier',
                        icon: const DuoIcon(DuoIcons.copy),
                        onPressed: () =>
                            Clipboard.setData(ClipboardData(text: i.spaced)),
                      ),
                      if (i.sendable)
                        IconButton(
                          tooltip: 'Envoyer à nouveau l’e-mail',
                          icon: const DuoIcon(DuoIcons.paperPlaneTilt),
                          onPressed: _busy ? null : () => _send(i),
                        ),
                      IconButton(
                        tooltip: 'Prolonger de 14 jours',
                        icon: const DuoIcon(DuoIcons.clockClockwise),
                        onPressed: _busy
                            ? null
                            : () => _run(() => app.extendInvite(i.code)),
                      ),
                      IconButton(
                        tooltip: 'Supprimer',
                        icon: const DuoIcon(DuoIcons.trash),
                        onPressed: _busy
                            ? null
                            : () => _run(() => app.deleteInvite(i.code)),
                      ),
                    ],
                  ),
          ),
      ],
    );
  }
}

/// The code, sent by e-mail to [name] if the server could, else to pass on. [name]'s is valid until
/// its date, which an invite given again keeps.
Future<void> showInvite(
  BuildContext context,
  NewInvite invite, {
  String? name,
  String? email,
}) {
  final passOn = 'Envoie ce code à $name${email == null ? '' : ', à $email'}.';
  final sent = invite.emailTo == null
      ? passOn
      : invite.emailError == null
      ? 'Ce code a été envoyé par e-mail à $name, à ${invite.emailTo}.'
      : '${errorText(invite.emailError!)} $passOn';
  return showSecret(
    context,
    title: name == null ? 'Nouvelle invitation' : 'Invitation pour $name',
    message: name == null
        ? 'Envoie ce code à la personne à inviter. Il sert une fois, pendant 14 jours : elle choisit « J’ai reçu un code d’invitation » à la connexion.'
        : '$sent Il sert une fois, jusqu’au ${frDate(invite.expiresAt)} : à la connexion, sous « J’ai reçu un code d’invitation », il ouvre un compte relié à sa fiche de membre.',
    secret: spacedCode(invite.code),
  );
}
