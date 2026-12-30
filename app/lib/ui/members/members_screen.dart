import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../branch_logo.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../search_field.dart';
import '../shell.dart';
import '../year_bar.dart';
import 'member_search.dart';
import 'members_year.dart';
import 'section_screen.dart';

/// By scout year, the sections whose members the member may read: their own for an animateur, every
/// one for the unit staff and for an administrator, with the délégués. A search lists, in their
/// place, the members of these sections whose card holds what is typed.
class MembersScreen extends StatefulWidget {
  const MembersScreen({super.key});

  @override
  State<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends State<MembersScreen> with ReloadsWhenBack {
  Registry? _registry;

  /// Null for the current one.
  int? _yearId;

  /// The one turned to, until it is read.
  ScoutYear? _asked;
  Object? _error;
  var _busy = false;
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
    final yearId = _yearId;
    try {
      final got = await context.readApp.registry(yearId);
      if (!mounted || yearId != _yearId) return;
      setState(() {
        _registry = got;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// The members shown stay until those of the other year are read.
  Future<void> _choose(ScoutYear year) async {
    final yearId = year.current ? null : year.id;
    setState(() => _asked = year);
    try {
      final got = await context.readApp.registry(yearId);
      // Another year may have been turned to meanwhile.
      if (!mounted || _asked != year) return;
      setState(() {
        _registry = got;
        _yearId = yearId;
        _asked = null;
      });
    } catch (e) {
      if (!mounted || _asked != year) return;
      setState(() => _asked = null);
      showError(context, e);
    }
  }

  Future<void> _openYears() async {
    await context.push('/members/years');
    await _load();
  }

  Future<void> _openDelegates() async {
    await context.push(membersPath('delegates', _yearId));
    await _load();
  }

  Future<void> _create() async {
    if (await editSection(context) == true) await _load();
  }

  Future<void> _open(Section section) async {
    await context.push(membersPath('sections/${section.id}', _yearId));
    await _load();
  }

  Future<void> _show(Person person) async {
    await context.push(membersPath('people/${person.id}', _yearId));
    await _load();
  }

  /// The file is read twice by the server: first to show what the import would do, then, once
  /// confirmed, to do it.
  Future<void> _importDesk(ScoutYear year) async {
    final app = context.readApp;
    final file = await app.filePick.csv();
    if (file == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final preview = await app.deskImport(file, yearId: year.id, apply: false);
      if (!mounted) return;
      final go = await showDialog<bool>(
        context: context,
        builder: (_) => _DeskPreview(preview, year),
      );
      if (go != true) return;
      final done = await app.deskImport(file, yearId: year.id, apply: true);
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Import Desk de ${year.label} terminé : ${membersText(done.people)}.',
          ),
        ),
      );
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final registry = _registry;
    if (registry == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : PageBody(children: [Text(errorText(_error!))]);
    }
    final theme = Theme.of(context);
    final admin = context.app.user?.isAdmin ?? false;
    final last = registry.lastDeskImport;
    final year = registry.year;
    const unitBranches = {Branch.route, Branch.iama, Branch.staff};
    final youth = [
      for (final s in registry.sections)
        if (!unitBranches.contains(s.branch)) s,
    ];
    final unit = [
      for (final s in registry.sections)
        if (unitBranches.contains(s.branch)) s,
    ];
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 4),
      child: Text(text, style: theme.textTheme.titleMedium),
    );
    final none = registry.sections.isEmpty && !registry.canImport;
    final searching = _search.text.trim().isNotEmpty;
    final found = [
      for (final m in registry.people)
        if (cardMatches(m.person, _search.text)) m,
    ];
    Widget section(Section s, String subtitle) => ListTile(
      contentPadding: EdgeInsets.zero,
      leading: BranchLogo(s.branch),
      title: Text(s.name),
      subtitle: Text(subtitle),
      trailing: const Icon(LineIcons.caretRight),
      onTap: () => _open(s),
    );
    return RefreshIndicator(
      onRefresh: _load,
      child: PageBody(
        children: [
          if (none)
            Text(
              registry.linked
                  ? 'Tu n’as accès aux membres d’aucune section. Les animateurs voient ceux de leur section, et le staff d’unité ceux de toutes.'
                  : 'Ton compte n’est relié à aucun membre de l’unité, l’application ne sait donc pas encore quelle section est la tienne. Un administrateur le relie à ta fiche dans le mode admin, onglet « Utilisateurs ».',
            )
          else ...[
            if (year == null) ...[
              Text(
                admin
                    ? 'Aucune année scoute pour l’instant : ajoute la première, puis importes-y les membres de Desk.'
                    : 'Aucune année scoute pour l’instant : un administrateur les ajoute ici, puis les membres s’y importent de Desk.',
              ),
              if (admin) ...[
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    onPressed: _openYears,
                    icon: const Icon(LineIcons.plus),
                    label: const Text('Ajouter une année scoute'),
                  ),
                ),
              ],
            ] else
              Row(
                children: [
                  Expanded(
                    child: YearBar(
                      years: registry.years,
                      year: registry.years.firstWhere(
                        (y) => y.id == (_asked ?? year).id,
                      ),
                      current: registry.years.firstWhere((y) => y.current),
                      label: (y) => y.label,
                      onShow: _choose,
                    ),
                  ),
                  if (admin)
                    IconButton(
                      tooltip: 'Années scoutes',
                      icon: const AppIcon(AppIcons.pencilSimple),
                      onPressed: _openYears,
                    ),
                ],
              ),
            const SizedBox(height: 16),
          ],
          if (registry.people.isNotEmpty) ...[
            SearchField(
              _search,
              label: 'Rechercher un membre',
              onChanged: () => setState(() {}),
            ),
            const SizedBox(height: 16),
          ],
          if (searching) ...[
            if (found.isEmpty) const Text('Aucun membre ne correspond.'),
            for (final (:person, :sections, memberships: _) in found)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: NameWithTotem(
                  person.name,
                  bothTotems(person.totem, person.cubTotem?.name),
                ),
                subtitle: Text(
                  sections.isEmpty
                      ? 'Dans aucune section'
                      : sections.join(', '),
                ),
                onTap: () => _show(person),
              ),
          ] else if (!none) ...[
            if (registry.canImport)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (admin)
                    FilledButton.icon(
                      onPressed: _create,
                      icon: const Icon(LineIcons.plus),
                      label: const Text('Nouvelle section'),
                    ),
                  OutlinedButton.icon(
                    onPressed: _busy || year == null
                        ? null
                        : () => _importDesk(year),
                    icon: const AppIcon(AppIcons.fileArrowUp),
                    label: const Text('Importer de Desk'),
                  ),
                ],
              ),
            if (year != null) ...[
              const SizedBox(height: 8),
              Text(
                last == null
                    ? registry.canImport
                          ? 'Les membres de ${year.label} ne sont pas encore importés : exporte de Desk les membres avec contacts (CSV), puis importe-les ici.'
                          : 'Les membres de ${year.label} ne sont pas encore importés de Desk.'
                    : 'Dernier import Desk de ${year.label} le ${frDate(last.at)}${last.by == null ? '' : ' par ${last.by}'} : ${membersText(last.people)}.',
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (youth.isNotEmpty || registry.canImport) heading('Sections'),
            if (youth.isEmpty && registry.canImport)
              const Text('Aucune section pour l’instant.'),
            for (final s in youth)
              section(s, '${s.branch.label} · ${membersText(s.members!)}'),
            if (unit.isNotEmpty || registry.delegates != null) heading('Unité'),
            for (final s in unit)
              section(
                s,
                s.branch == Branch.staff
                    ? membersText(s.members!)
                    : '${s.branch.label} · ${membersText(s.members!)}',
              ),
            if (registry.delegates case final delegates?)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const BranchLogo(Branch.staff),
                title: const Text('Délégués'),
                subtitle: Text(membersText(delegates)),
                trailing: const Icon(LineIcons.caretRight),
                onTap: _openDelegates,
              ),
          ],
        ],
      ),
    );
  }
}

/// « Dans Desk : BALADINS GOONIES (BH099B1) »; null for a section Desk does not know.
String? deskOrigin(Section s) => s.deskCode == null
    ? null
    : 'Dans Desk : ${s.deskName ?? 'sans section'} (${s.deskCode})';

/// « 1 membre », « 41 membres ».
String membersText(int n) => '$n membre${n > 1 ? 's' : ''}';

String _sections(List<String> names) =>
    names.isEmpty ? 'Sans section' : names.join(', ');

class _DeskPreview extends StatelessWidget {
  const _DeskPreview(this.preview, this.year);

  final DeskImport preview;
  final ScoutYear year;

  @override
  Widget build(BuildContext context) {
    final p = preview;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall;
    final error = theme.colorScheme.error;
    final before = switch (p.comparedTo) {
      final from? when from != year.startYear => scoutYearLabel(from),
      _ => null,
    };
    Widget member(Widget name, String detail) => ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: name,
      subtitle: Text(detail, style: muted),
    );
    List<Widget> byFunctions(List<DeskListed> people) => [
      for (final (function, members) in byFunction(
        people,
        (m) => m.functions,
      )) ...[
        const SizedBox(height: 8),
        Text(
          '$function (${members.length})',
          style: theme.textTheme.titleSmall,
        ),
        for (final m in members)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Expanded(child: NameWithTotem(m.name, m.totem)),
                if (m.functions.contains(animateurResponsable))
                  Text(animateurResponsable, style: muted),
                if (m.patrol case final patrol?) Text(patrol, style: muted),
              ],
            ),
          ),
      ],
    ];
    return AlertDialog(
      title: Text('Importer de Desk en ${year.label} ?'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${membersText(p.people)} dans le fichier, dont ${p.arriving.length} nouveau${p.arriving.length > 1 ? 'x' : ''}${before == null ? '' : ' par rapport à $before'}.',
          ),
          for (final m in p.arriving)
            member(NameWithTotem(m.name, m.totem), m.sections.join(', ')),
          if (p.moving.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              p.moving.length == 1
                  ? '1 membre change de section.'
                  : '${p.moving.length} membres changent de section.',
            ),
            for (final m in p.moving)
              member(
                NameWithTotem(m.name, m.totem),
                '${_sections(m.from)} → ${_sections(m.sections)}',
              ),
          ],
          if (p.leaving.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(switch ((p.leaving.length, before)) {
              (1, null) =>
                '1 membre n’est plus dans Desk : il sera retiré de ${year.label}.',
              (final n, null) =>
                '$n membres ne sont plus dans Desk : ils seront retirés de ${year.label}.',
              (1, final before) =>
                '1 membre quitte l’unité : il reste dans $before, sans être repris en ${year.label}.',
              (final n, final before) =>
                '$n membres quittent l’unité : ils restent dans $before, sans être repris en ${year.label}.',
            }, style: TextStyle(color: error)),
            for (final m in p.leaving)
              member(NameWithTotem(m.name, m.totem), _sections(m.sections)),
          ],
          const SizedBox(height: 8),
          for (final s in p.sections)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(left: 8),
              expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
              leading: BranchLogo(s.branch, size: 40),
              title: Text(s.name),
              subtitle: Text(switch (s.state) {
                DeskSectionState.kept => membersText(s.members),
                DeskSectionState.linked =>
                  '${membersText(s.members)} · rejoint la section du même nom',
                DeskSectionState.created =>
                  '${membersText(s.members)} · nouvelle section',
              }, style: muted),
              children: byFunctions(s.people),
            ),
          if (p.delegates.isNotEmpty)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(left: 8),
              expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
              leading: const BranchLogo(Branch.staff, size: 40),
              title: const Text('Délégués'),
              subtitle: Text(
                p.delegates.length == 1
                    ? '1 membre, compté dans sa section'
                    : '${p.delegates.length} membres, comptés dans leur section',
                style: muted,
              ),
              children: byFunctions(p.delegates),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Importer'),
        ),
      ],
    );
  }
}

/// Creates a section, or edits [section]; true once saved.
Future<bool?> editSection(BuildContext context, {Section? section}) {
  final app = context.readApp;
  return showDialog<bool>(
    context: context,
    builder: (_) => _SectionDialog(
      section: section,
      save: (name, branch) => section == null
          ? app.createSection(name, branch)
          : app.updateSection(section.id, name, branch),
    ),
  );
}

class _SectionDialog extends StatefulWidget {
  const _SectionDialog({this.section, required this.save});

  final Section? section;
  final Future<void> Function(String name, Branch branch) save;

  @override
  State<_SectionDialog> createState() => _SectionDialogState();
}

class _SectionDialogState extends State<_SectionDialog> {
  late final _name = TextEditingController(text: widget.section?.name);
  late Branch? _branch = widget.section?.branch;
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
      await widget.save(_name.text.trim(), _branch!);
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
    final scheme = Theme.of(context).colorScheme;
    final ready = !_busy && _branch != null && _name.text.trim().isNotEmpty;
    return AlertDialog(
      title: Text(
        widget.section == null ? 'Nouvelle section' : 'Modifier la section',
      ),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _name,
            autofocus: widget.section == null,
            maxLength: 80,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Nom'),
            onChanged: (_) => setState(() {}),
          ),
          if (widget.section case final section? when section.deskCode != null)
            Text(
              '${deskOrigin(section)}. L’import la reconnaît à ce code, quel que soit son nom ici.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          const SizedBox(height: 8),
          Text('Branche', style: Theme.of(context).textTheme.titleSmall),
          for (final b in Branch.values)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              selected: b == _branch,
              selectedTileColor: scheme.secondaryContainer,
              leading: BranchLogo(b, size: 40),
              title: Text(b.label),
              trailing: b == _branch ? const Icon(LineIcons.check) : null,
              onTap: () => setState(() => _branch = b),
            ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: TextStyle(color: scheme.error)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: ready ? _save : null,
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}
