import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/models.dart';
import '../icons.dart';
import '../messages.dart';
import '../scope.dart';
import '../shell.dart';
import 'balance_figures.dart';

/// What a family, or one of its members, still owes the unit, less what the unit still owes them.
int _balanceOf(Iterable<Entry> entries) {
  final (:due, :toRepay) = outstandingOf(entries);
  return due - toRepay;
}

/// « 35,00 € », « Réglé », or nothing without an entry.
String? _balanceText(Iterable<Entry> entries) => entries.isEmpty
    ? null
    : switch (_balanceOf(entries)) {
        0 => 'Réglé',
        final cents => euros(cents),
      };

String _operations(int n) => n == 1 ? '1 opération' : '$n opérations';

/// The family's or the families' income due, expenses to repay and balance.
Widget _figures(Iterable<Entry> entries) {
  final (:due, :toRepay) = outstandingOf(entries);
  return Figures([
    (label: 'À recevoir', cents: due, negativeShown: false),
    (label: 'À rembourser', cents: toRepay, negativeShown: false),
    (label: 'Solde', cents: due - toRepay, negativeShown: true),
  ]);
}

Widget _waiting(Object? error) => error == null
    ? const Center(child: CircularProgressIndicator())
    : PageBody(children: [Text(errorText(error))]);

Widget _title(BuildContext context, String title, ScoutYear? year) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Text(title),
    if (year != null)
      Text(year.label, style: Theme.of(context).textTheme.bodySmall),
  ],
);

/// The unit's families, each with its balance of a scout year across the sections, the most owed
/// first, which open on their members.
class FamiliesScreen extends StatefulWidget {
  const FamiliesScreen({super.key, required this.yearId});

  final int yearId;

  @override
  State<FamiliesScreen> createState() => _FamiliesScreenState();
}

class _FamiliesScreenState extends State<FamiliesScreen> {
  ScoutYear? _year;
  List<Family>? _families;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final got = await context.readApp.families(widget.yearId);
      if (!mounted) return;
      setState(() {
        _year = got.year;
        _families = got.families;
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sorted = [...?_families]
      ..sort((a, b) {
        final byBalance = _balanceOf(
          b.entries,
        ).compareTo(_balanceOf(a.entries));
        return byBalance != 0
            ? byBalance
            : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    return Scaffold(
      appBar: AppBar(title: _title(context, 'Familles', _year)),
      body: _families == null
          ? _waiting(_error)
          : RefreshIndicator(
              onRefresh: _load,
              child: PageBody(
                children: [
                  Text(
                    'Le solde d’une famille : ce que ses membres doivent encore à l’unité, toutes sections confondues, moins ce qu’elle leur doit encore. Une famille réunit les membres qui partagent dans Desk une adresse e-mail, un téléphone ou une adresse.',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 16),
                  _figures([for (final f in sorted) ...f.entries]),
                  if (sorted.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 16),
                      child: Text(
                        'Aucune famille : l’import Desk les forme à partir des adresses e-mail, des téléphones et des adresses que partagent les membres.',
                      ),
                    ),
                  for (final f in sorted)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const DuoIcon(DuoIcons.usersFour),
                      title: Text(f.name),
                      subtitle: Text(
                        [
                          f.members.map((m) => m.firstName).join(', '),
                          if (f.entries.isEmpty)
                            'aucune opération'
                          else
                            _operations(f.entries.length),
                        ].join(' · '),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_balanceText(f.entries) case final text?)
                            Text(text, style: theme.textTheme.titleSmall),
                          const Icon(LineIcons.caretRight),
                        ],
                      ),
                      onTap: () => _open(
                        '/compta/years/${widget.yearId}/families/${f.key}',
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

/// A family's balance of a scout year, then each of its members': their sections, and the income
/// they owe and the expenses they advanced, which open on them in their section.
class FamilyScreen extends StatefulWidget {
  const FamilyScreen({
    super.key,
    required this.yearId,
    required this.familyKey,
  });

  final int yearId;
  final String familyKey;

  @override
  State<FamilyScreen> createState() => _FamilyScreenState();
}

class _FamilyScreenState extends State<FamilyScreen> {
  ScoutYear? _year;
  List<Family>? _families;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final got = await context.readApp.families(widget.yearId);
      if (!mounted) return;
      setState(() {
        _year = got.year;
        _families = got.families;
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

  Widget _entry(FamilyEntry e) {
    final f = e.entry.fields;
    final expense = e.entry.kind == CategoryKind.expense;
    final status = switch ((expense, f.repaidOn)) {
      (false, null) => 'Due, pas encore reçue',
      (false, final on?) => 'Reçue le ${frDate(on)}',
      (true, null) => 'Avancée, à rembourser',
      (true, final on?) => 'Remboursée le ${frDate(on)}',
    };
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: DuoIcon(expense ? DuoIcons.minusCircle : DuoIcons.plusCircle),
      title: Text(f.description),
      subtitle: Text(
        '${frDate(f.date)} · ${e.activity} · ${e.section}\n$status',
      ),
      isThreeLine: true,
      trailing: Text(
        expense ? euros(-f.amount) : '+${euros(f.amount)}',
        style: Theme.of(context).textTheme.titleSmall,
      ),
      onTap: () => _open(
        '/compta/sections/${e.sectionId}/years/${widget.yearId}/counterparties/${f.counterpartyId}',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final family = _families
        ?.where((f) => f.key == widget.familyKey)
        .firstOrNull;
    return Scaffold(
      appBar: AppBar(
        title: _title(
          context,
          family == null ? 'Famille' : 'Famille ${family.name}',
          _year,
        ),
      ),
      body: _families == null
          ? _waiting(_error)
          : RefreshIndicator(
              onRefresh: _load,
              child: PageBody(
                children: [
                  if (family == null)
                    const Text(
                      'Cette famille n’existe plus : le dernier import Desk l’a formée autrement.',
                    )
                  else ...[
                    _figures(family.entries),
                    for (final m in family.members) ...[
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  m.name,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    color: theme.colorScheme.secondary,
                                  ),
                                ),
                                Text(
                                  m.sections.join(', '),
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          if (_balanceText([for (final e in m.entries) e.entry])
                              case final text?)
                            Text(text, style: theme.textTheme.titleSmall),
                        ],
                      ),
                      if (m.entries.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            'Aucune recette due ni dépense avancée en ${_year!.label}.',
                          ),
                        ),
                      for (final e in m.entries) _entry(e),
                    ],
                  ],
                ],
              ),
            ),
    );
  }
}
