import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/models.dart';
import '../admin/invites_part.dart';
import '../branch_logo.dart';
import '../detail_row.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';
import 'members_year.dart';
import 'patrol_dialog.dart';
import 'section_screen.dart';

/// A member's details, their contacts, the sections they are in and the other members of their
/// family in a scout year, each opening on its page where the reader may open it, and the account linked to them.
/// An administrator changes the account and the louveteau totem here and, in the current year, who
/// keeps a section's books.
class PersonScreen extends StatefulWidget {
  const PersonScreen({super.key, required this.personId, this.yearId});

  final int personId;
  final int? yearId;

  @override
  State<PersonScreen> createState() => _PersonScreenState();
}

class _PersonScreenState extends State<PersonScreen> with ReloadsWhenBack {
  Registry? _registry;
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
      final got = await context.readApp.registry(widget.yearId);
      if (!mounted) return;
      setState(() {
        _registry = got;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _open(String location) async {
    await context.push(location);
    await _load();
  }

  Future<void> _link(Person person) async {
    final app = context.readApp;
    try {
      final (:members, deskImportedAt: _) = await app.accounts();
      if (!mounted) return;
      final free = [
        for (final m in members)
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
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _invite(Person person) async {
    try {
      final invite = await context.readApp.createInvite(personId: person.id);
      if (!mounted) return;
      await showInvite(context, invite, name: person.name, email: person.email);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _nameCub(Person person) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _CubTotemDialog(person),
    );
    if (saved == true) await _load();
  }

  Future<void> _choosePatrol(
    Registry registry,
    Person person,
    Membership membership,
  ) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => PersonPatrolDialog(
        person: person,
        membership: membership,
        yearId: registry.year!.id,
        patrols: [
          for (final (patrol, _) in byPatrol([
            for (final r in registry.people)
              for (final m in r.memberships)
                if (m.sectionId == membership.sectionId) m,
          ], (m) => m.patrol))
            ?patrol,
        ],
      ),
    );
    if (saved == true) await _load();
  }

  Future<void> _setTreasurer(
    Person person,
    int sectionId,
    bool treasurer,
  ) async {
    try {
      await context.readApp.setTreasurer(sectionId, person.id, treasurer);
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _unlink(Person person) async {
    try {
      await context.readApp.linkPerson(person.id, null);
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final registry = _registry;
    final found = registry?.people
        .where((r) => r.person.id == widget.personId)
        .firstOrNull;
    return Scaffold(
      appBar: PageBar(title: Text(found?.person.name ?? '')),
      body: registry == null
          ? _error == null
                ? const Center(child: CircularProgressIndicator())
                : PageBody(children: [Text(errorText(_error!))])
          : RefreshIndicator(
              onRefresh: _load,
              child: PageBody(
                children: found == null
                    ? const [
                        Text(
                          'Ce membre n’est pas dans le registre de cette année, ou tu n’as pas accès à sa fiche.',
                        ),
                      ]
                    : _card(registry, found),
              ),
            ),
    );
  }

  List<Widget> _card(Registry registry, RegisteredPerson found) {
    final p = found.person;
    final admin = context.app.user?.isAdmin ?? false;
    final current = registry.year?.current ?? false;
    final theme = Theme.of(context);
    Widget link({
      required Widget leading,
      required Widget title,
      required String subtitle,
      required String? to,
    }) => ListTile(
      contentPadding: EdgeInsets.zero,
      leading: leading,
      title: title,
      subtitle: Text(subtitle),
      trailing: to == null ? null : const Icon(LineIcons.caretRight),
      onTap: to == null ? null : () => _open(to),
    );
    return [
      OtherYear(registry.year),
      if (p.totem != null) DetailRow(AppIcons.pawPrint, 'Totem : ${p.totem}'),
      if (p.cubTotem case final cub?)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const AppIcon(AppIcons.tree),
          title: Text('Totem louveteau : ${cub.name ?? 'à définir'}'),
          trailing: cub.fixed || !admin
              ? null
              : IconButton(
                  tooltip: 'Modifier le totem louveteau',
                  icon: const AppIcon(AppIcons.pencilSimple),
                  onPressed: () => _nameCub(p),
                ),
        ),
      if (p.birthDate != null) DetailRow(AppIcons.cake, bornText(p.birthDate!)),
      if (p.email != null)
        DetailRow(AppIcons.envelopeSimple, p.email!, copy: true),
      if (p.mobile != null)
        DetailRow(AppIcons.deviceMobile, p.mobile!, copy: true),
      if (p.phone != null) DetailRow(AppIcons.phone, p.phone!, copy: true),
      if (p.address != null)
        DetailRow(AppIcons.house, p.address!, trailing: _mapButton(p.address!)),
      for (final c in p.contacts) ...[
        const Divider(),
        Text(c.title, style: theme.textTheme.titleSmall),
        if (c.email != null)
          DetailRow(AppIcons.envelopeSimple, c.email!, copy: true),
        if (c.mobile != null)
          DetailRow(AppIcons.deviceMobile, c.mobile!, copy: true),
        if (c.phone != null) DetailRow(AppIcons.phone, c.phone!, copy: true),
      ],
      const Divider(),
      Text(
        found.memberships.length > 1 ? 'Sections' : 'Section',
        style: theme.textTheme.titleSmall,
      ),
      if (found.memberships.isEmpty) const Text('Dans aucune section'),
      for (final m in found.memberships) ...[
        link(
          leading: BranchLogo(m.branch, size: 40),
          title: Text(m.name),
          subtitle: [
            for (final f in m.functions) f == ledFunction ? 'Animé' : f,
          ].join(', '),
          to: registry.sections.any((s) => s.id == m.sectionId)
              ? membersPath('sections/${m.sectionId}', widget.yearId)
              : null,
        ),
        if (m.branch.patrol case final kind?
            when m.functions.contains(ledFunction))
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const AppIcon(AppIcons.usersFour),
            title: Text('$kind : ${m.patrol ?? 'à définir'}'),
            trailing: registry.sections.any((s) => s.id == m.sectionId)
                ? IconButton(
                    tooltip: 'Modifier la ${kind.toLowerCase()}',
                    icon: const AppIcon(AppIcons.pencilSimple),
                    onPressed: () => _choosePatrol(registry, p, m),
                  )
                : null,
          ),
        if (admin && current && m.functions.any((f) => f != ledFunction))
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const AppIcon(AppIcons.wallet),
            title: const Text('Comptable de la section'),
            subtitle: p.userName == null
                ? const Text('Sans compte relié, la Compta lui reste fermée.')
                : null,
            value: m.treasurer,
            onChanged: (v) => _setTreasurer(p, m.sectionId, v),
          )
        else if (m.treasurer)
          const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: AppIcon(AppIcons.wallet),
            title: Text('Comptable de la section'),
          ),
      ],
      if (p.family.isNotEmpty) ...[
        const Divider(),
        Text('De la même famille', style: theme.textTheme.titleSmall),
        for (final f in p.family)
          link(
            leading: const AppIcon(AppIcons.usersFour),
            title: NameWithTotem(f.name, bothTotems(f.totem, f.cubTotem)),
            subtitle: f.sections.join(', '),
            to: registry.people.any((r) => r.person.id == f.id)
                ? membersPath('people/${f.id}', widget.yearId)
                : null,
          ),
      ],
      const Divider(),
      if (p.userName == null)
        const Text('Pas de compte dans 99e Admin.')
      else
        Text('Compte : ${p.userName}'),
      if (admin) ...[
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (p.userName != null)
              OutlinedButton(
                onPressed: () => _unlink(p),
                child: const Text('Délier le compte'),
              )
            else ...[
              if (current && p.functions.any((f) => f != ledFunction))
                FilledButton(
                  onPressed: () => _invite(p),
                  child: const Text('Inviter'),
                ),
              OutlinedButton(
                onPressed: () => _link(p),
                child: const Text('Relier à un compte'),
              ),
            ],
          ],
        ),
      ],
    ];
  }
}

Widget _mapButton(String address) {
  // Every iPhone has Plans; Google Maps may not be installed there.
  final (app, url) = defaultTargetPlatform == TargetPlatform.iOS
      ? ('Plans', Uri.https('maps.apple.com', '/', {'q': address}))
      : (
          'Google Maps',
          Uri.https('www.google.com', '/maps/search/', {
            'api': '1',
            'query': address,
          }),
        );
  return IconButton(
    tooltip: 'Ouvrir dans $app',
    icon: const AppIcon(AppIcons.mapPin),
    onPressed: () => launchUrl(url, mode: LaunchMode.externalApplication),
  );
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
