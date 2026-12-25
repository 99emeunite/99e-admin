import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/models.dart';
import '../admin/invites_screen.dart';
import '../icons.dart';
import '../messages.dart';
import '../scope.dart';
import 'section_screen.dart';

/// A member's details, their contacts, their family, the account linked to them and, for an animateur of the section
/// [sectionId], whether they keep its books. An administrator changes the account, the books' keeper
/// and the louveteau totem from it: pops true once one of them changed.
class PersonDialog extends StatelessWidget {
  const PersonDialog(this.person, {super.key, this.sectionId});

  final Person person;

  /// Null outside a section: the books are kept by section.
  final int? sectionId;

  Future<void> _link(BuildContext context) async {
    final app = context.readApp;
    try {
      final users = await app.members();
      if (!context.mounted) return;
      final free = [
        for (final m in users)
          if (m.personId == null) m.user,
      ];
      final chosen = await showDialog<User>(
        context: context,
        builder: (context) => SimpleDialog(
          title: Text('Relier ${person.firstName} à un compte'),
          children: [
            if (free.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 24),
                child: Text('Tous les comptes sont déjà reliés à un membre.'),
              ),
            for (final u in free)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, u),
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(u.name),
                  subtitle: Text(u.email),
                ),
              ),
          ],
        ),
      );
      if (chosen == null) return;
      await app.linkPerson(person.id, chosen.id);
      if (context.mounted) Navigator.pop(context, true);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  Future<void> _invite(BuildContext context) async {
    try {
      final invite = await context.readApp.createInvite(personId: person.id);
      if (!context.mounted) return;
      await showInvite(context, invite, name: person.name, email: person.email);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  Future<void> _nameCub(BuildContext context) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _CubTotemDialog(person),
    );
    if (saved == true && context.mounted) Navigator.pop(context, true);
  }

  Future<void> _setTreasurer(
    BuildContext context,
    int sectionId,
    bool treasurer,
  ) async {
    try {
      await context.readApp.setTreasurer(sectionId, person.id, treasurer);
      if (context.mounted) Navigator.pop(context, true);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  Future<void> _unlink(BuildContext context) async {
    try {
      await context.readApp.linkPerson(person.id, null);
      if (context.mounted) Navigator.pop(context, true);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = person;
    final admin = context.app.user?.isAdmin ?? false;
    Widget row(DuoIconData icon, String text, {bool copy = false}) => ListTile(
      contentPadding: EdgeInsets.zero,
      leading: DuoIcon(icon),
      title: SelectableText(text),
      trailing: copy
          ? IconButton(
              tooltip: 'Copier',
              icon: const DuoIcon(DuoIcons.copy),
              onPressed: () => Clipboard.setData(ClipboardData(text: text)),
            )
          : null,
    );
    return AlertDialog(
      title: Text(p.name),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (p.totem != null) row(DuoIcons.pawPrint, 'Totem : ${p.totem}'),
          if (p.cubTotem case final cub?)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const DuoIcon(DuoIcons.tree),
              title: Text('Totem louveteau : ${cub.name ?? 'à définir'}'),
              trailing: cub.fixed || !admin
                  ? null
                  : IconButton(
                      tooltip: 'Modifier le totem louveteau',
                      icon: const DuoIcon(DuoIcons.pencilSimple),
                      onPressed: () => _nameCub(context),
                    ),
            ),
          if (p.birthDate != null) row(DuoIcons.cake, bornText(p.birthDate!)),
          if (p.email != null)
            row(DuoIcons.envelopeSimple, p.email!, copy: true),
          if (p.mobile != null)
            row(DuoIcons.deviceMobile, p.mobile!, copy: true),
          if (p.phone != null) row(DuoIcons.phone, p.phone!, copy: true),
          if (p.address != null) row(DuoIcons.house, p.address!),
          for (final c in p.contacts) ...[
            const Divider(),
            Text(c.title, style: Theme.of(context).textTheme.titleSmall),
            if (c.email != null)
              row(DuoIcons.envelopeSimple, c.email!, copy: true),
            if (c.mobile != null)
              row(DuoIcons.deviceMobile, c.mobile!, copy: true),
            if (c.phone != null) row(DuoIcons.phone, c.phone!, copy: true),
          ],
          if (p.family.isNotEmpty) ...[
            const Divider(),
            Text(
              'De la même famille',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            for (final f in p.family)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const DuoIcon(DuoIcons.usersFour),
                title: Text(f.name),
                subtitle: Text(f.sections.join(', ')),
              ),
          ],
          const Divider(),
          if (sectionId case final sectionId?
              when admin && p.functions.any((f) => f != ledFunction))
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const DuoIcon(DuoIcons.wallet),
              title: const Text('Comptable de la section'),
              subtitle: p.userName == null
                  ? const Text('Sans compte relié, la Compta lui reste fermée.')
                  : null,
              value: p.treasurer,
              onChanged: (v) => _setTreasurer(context, sectionId, v),
            )
          else if (p.treasurer)
            const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: DuoIcon(DuoIcons.wallet),
              title: Text('Comptable de la section'),
            ),
          if (p.userName == null)
            const Text('Pas de compte dans 99e Admin.')
          else
            Text('Compte : ${p.userName}'),
        ],
      ),
      actions: [
        if (admin &&
            p.userName == null &&
            p.functions.any((f) => f != ledFunction))
          TextButton(
            onPressed: () => _invite(context),
            child: const Text('Inviter'),
          ),
        if (admin && p.userName == null)
          TextButton(
            onPressed: () => _link(context),
            child: const Text('Relier à un compte'),
          )
        else if (admin)
          TextButton(
            onPressed: () => _unlink(context),
            child: const Text('Délier le compte'),
          ),
        FilledButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Fermer'),
        ),
      ],
    );
  }
}

class _CubTotemDialog extends StatefulWidget {
  const _CubTotemDialog(this.person);

  final Person person;

  @override
  State<_CubTotemDialog> createState() => _CubTotemDialogState();
}

class _CubTotemDialogState extends State<_CubTotemDialog> {
  late final _name = TextEditingController(text: widget.person.cubTotem!.name);
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.readApp.setCubTotem(widget.person.id, _name.text.trim());
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Totem louveteau de ${widget.person.firstName}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _name,
            autofocus: true,
            maxLength: 80,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Totem louveteau',
              helperText: 'Montré à la place du totem dans la meute.',
            ),
            onSubmitted: (_) => _busy ? null : _save(),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}
