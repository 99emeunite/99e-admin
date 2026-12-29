import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../branch_logo.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../search_field.dart';
import '../shell.dart';
import 'member_search.dart';
import 'members_screen.dart';
import 'members_year.dart';
import 'patrol_dialog.dart';

/// A section and its members in a scout year, as Desk lists them, grouped by function, the animés by
/// sizaine or patrouille, those who lead it first, which whoever reads the page may define.
class SectionScreen extends StatefulWidget {
  const SectionScreen({super.key, required this.sectionId, this.yearId});

  final int sectionId;
  final int? yearId;

  @override
  State<SectionScreen> createState() => _SectionScreenState();
}

class _SectionScreenState extends State<SectionScreen> with ReloadsWhenBack {
  ScoutYear? _year;
  Section? _section;
  List<Person>? _people;
  Object? _error;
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
      final got = await context.readApp.sectionPeople(
        widget.sectionId,
        widget.yearId,
      );
      if (!mounted) return;
      setState(() {
        _year = got.year;
        _section = got.section;
        _people = got.people;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _edit() async {
    if (await editSection(context, section: _section) == true) await _load();
  }

  Future<void> _delete() async {
    final section = _section!;
    if (!await confirm(
      context,
      title: 'Supprimer la section ${section.name} ?',
      message: section.branch == Branch.staff || _people!.isEmpty
          ? 'Elle disparaîtra de la liste des sections, et ses membres n’y seront plus, dans aucune année.'
          : 'Elle disparaîtra de la liste des sections, et ses membres n’y seront plus, dans aucune année. Si elle est encore dans Desk, le prochain import la recréera.',
      action: 'Supprimer',
    )) {
      return;
    }
    if (!mounted) return;
    try {
      await context.readApp.deleteSection(section.id);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  List<Person> _found(List<Person> people) => [
    for (final p in people)
      if (cardMatches(p, _search.text)) p,
  ];

  Future<void> _show(Person person) async {
    await context.push(membersPath('people/${person.id}', widget.yearId));
    await _load();
  }

  Widget _member(Person p) {
    final details = [
      if (p.functions.contains(animateurResponsable)) animateurResponsable,
      if (p.birthDate case final born?) bornText(born),
      if (p.sectionYear case final sectionYear?) sectionYearText(sectionYear),
    ];
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: NameWithTotem(p.name, p.shownTotem),
      subtitle: details.isEmpty ? null : Text(details.join(' · ')),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (p.leadsPatrol)
            Text(
              _section!.branch.patrolLeader!,
              style: Theme.of(context).textTheme.labelLarge,
            ),
          if (p.treasurer)
            const Tooltip(
              message: 'Comptable de la section',
              child: AppIcon(AppIcons.wallet),
            ),
          if (p.userName != null)
            Tooltip(
              message: 'Compte : ${p.userName}',
              child: const AppIcon(AppIcons.userCircle),
            ),
        ],
      ),
      onTap: () => _show(p),
    );
  }

  /// Opens the sizaine or patrouille [name] of [section], or a new one.
  Future<void> _define(
    Section section,
    List<Person> people, [
    String? name,
  ]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => PatrolDialog(
        section: section,
        yearId: _year!.id,
        name: name,
        led: [
          for (final p in people)
            if (p.functions.contains(ledFunction)) p,
        ],
      ),
    );
    if (saved == true) await _load();
  }

  /// The animés [found] among [people], by sizaine or patrouille.
  List<Widget> _patrols(
    Section section,
    List<Person> people,
    List<Person> found,
  ) {
    final kind = section.branch.patrol!;
    final theme = Theme.of(context);
    final groups = byPatrol(found, (p) => p.patrol);
    return [
      for (final (name, members) in groups) ...[
        if (name != null || groups.length > 1)
          Row(
            children: [
              Expanded(
                child: Text(
                  name == null
                      ? 'Sans ${kind.toLowerCase()} (${members.length})'
                      : '$kind $name (${members.length})',
                  style: theme.textTheme.labelLarge,
                ),
              ),
              if (name != null)
                IconButton(
                  tooltip: 'Modifier : $kind $name',
                  icon: const AppIcon(AppIcons.pencilSimple),
                  onPressed: () => _define(section, people, name),
                ),
            ],
          ),
        for (final p in members)
          if (p.leadsPatrol) _member(p),
        for (final p in members)
          if (!p.leadsPatrol) _member(p),
      ],
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          icon: const Icon(LineIcons.plus),
          label: Text('Nouvelle ${kind.toLowerCase()}'),
          onPressed: () => _define(section, people),
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final section = _section;
    final people = _people;
    return Scaffold(
      appBar: PageBar(
        title: Text(section?.name ?? ''),
        actions: [
          if (section != null && (context.app.user?.isAdmin ?? false)) ...[
            IconButton(
              tooltip: 'Modifier',
              icon: const AppIcon(AppIcons.pencilSimple),
              onPressed: _edit,
            ),
            IconButton(
              tooltip: 'Supprimer',
              icon: const AppIcon(AppIcons.trash),
              onPressed: _delete,
            ),
          ],
        ],
      ),
      body: section == null || people == null
          ? _error == null
                ? const Center(child: CircularProgressIndicator())
                : PageBody(children: [Text(errorText(_error!))])
          : RefreshIndicator(
              onRefresh: _load,
              child: PageBody(
                children: [
                  OtherYear(_year),
                  Row(
                    children: [
                      BranchLogo(section.branch),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${section.branch.label} · ${membersText(people.length)}',
                            ),
                            if (deskOrigin(section) case final origin?)
                              Text(
                                origin,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (people.isEmpty)
                    const Text(
                      'Desk ne compte encore personne dans cette section.',
                    )
                  else
                    SearchField(
                      _search,
                      label: 'Rechercher un membre',
                      onChanged: () => setState(() {}),
                    ),
                  if (people.isNotEmpty && _found(people).isEmpty) ...[
                    const SizedBox(height: 16),
                    const Text('Aucun membre ne correspond.'),
                  ],
                  for (final (function, members) in byFunction(
                    _found(people),
                    (p) => p.functions,
                  )) ...[
                    const SizedBox(height: 16),
                    Text(
                      '$function (${members.length})',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    if (function == _led && section.branch.patrol != null)
                      ..._patrols(section, people, members)
                    else
                      for (final p in members) _member(p),
                  ],
                ],
              ),
            ),
    );
  }
}

/// Desk's function for who leads a section, listed first among its [_animateur]s.
const animateurResponsable = 'Animateur responsable';
const _animateur = 'Animateur';

const _shownFirst = ["Animateur d'unité", _animateur];

/// Desk's « Scout »: the members led, shown last, under [_led].
const ledFunction = 'Scout';
const _led = 'Animés';

/// Desk names a function in the singular. One missing here keeps Desk's name.
const _plurals = {
  _animateur: 'Animateurs',
  "Animateur d'unité": "Animateurs d'unité",
  "Equipier d'unité": "Equipiers d'unité",
  'Délégué': 'Délégués',
  'Suppléant délégué': 'Suppléants délégués',
};

/// [_shownFirst], then the other functions in alphabetical order, the members led (« Animés »)
/// last.
List<(String, List<T>)> byFunction<T>(
  List<T> members,
  List<String> Function(T) functionsOf,
) {
  final groups = <String, List<T>>{};
  bool leads(T m) => functionsOf(m).contains(animateurResponsable);
  for (final m in [
    ...members.where(leads),
    ...members.where((m) => !leads(m)),
  ]) {
    // A set: Desk may give someone both functions in one section.
    for (final f in {
      for (final f in functionsOf(m))
        f == animateurResponsable ? _animateur : f,
    }) {
      (groups[f] ??= []).add(m);
    }
  }
  int rank(String f) => f == ledFunction
      ? _shownFirst.length + 1
      : (_shownFirst.contains(f) ? _shownFirst.indexOf(f) : _shownFirst.length);
  final functions = groups.keys.toList()
    ..sort((a, b) {
      final byRank = rank(a).compareTo(rank(b));
      return byRank != 0 ? byRank : a.compareTo(b);
    });
  String title(String f) {
    if (f == ledFunction) return _led;
    if (f.isEmpty) return 'Sans fonction';
    return groups[f]!.length > 1 ? _plurals[f] ?? f : f;
  }

  return [for (final f in functions) (title(f), groups[f]!)];
}

/// « Baloo Peeters · Ours brun », the totem in the muted colour.
class NameWithTotem extends StatelessWidget {
  const NameWithTotem(this.name, this.totem, {super.key});

  final String name;
  final String? totem;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      text: name,
      children: [
        if (totem != null)
          TextSpan(
            text: ' · $totem',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    ),
  );
}

/// « 3e année ».
String sectionYearText(SectionYear sectionYear) => switch (sectionYear.year) {
  final year? => '${ordinal(year)} année',
  null => 'année à définir',
};

/// « 04/03/2016 · 10 ans ».
String bornText(DateTime birth) {
  final now = DateTime.now();
  var age = now.year - birth.year;
  if (now.month < birth.month ||
      (now.month == birth.month && now.day < birth.day)) {
    age--;
  }
  return '${frDate(birth)} · $age an${age > 1 ? 's' : ''}';
}
