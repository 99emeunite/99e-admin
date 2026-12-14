import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../messages.dart';
import '../scope.dart';
import '../shell.dart';
import 'entry_dialog.dart';
import 'section_activities.dart';
import 'section_bank_accounts.dart';

/// A section's page for a scout year, under tabs: its expenses and income, the latest first, which
/// its treasurers enter; its activities that year; its bank accounts.
class BooksScreen extends StatefulWidget {
  const BooksScreen({super.key, required this.sectionId, required this.yearId});

  final int sectionId;
  final int yearId;

  @override
  State<BooksScreen> createState() => _BooksScreenState();
}

class _BooksScreenState extends State<BooksScreen> {
  Section? _section;
  ScoutYear? _year;
  var _canWrite = false;
  var _unitTreasurer = false;
  List<Activity> _activities = [];
  List<ComptaCategory> _categories = [];
  List<BankAccount> _bankAccounts = [];
  List<Counterparty> _counterparties = [];
  List<Entry> _entries = [];
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final got = await context.readApp.books(widget.sectionId, widget.yearId);
      if (!mounted) return;
      setState(() {
        _section = got.section;
        _year = got.year;
        _canWrite = got.canWrite;
        _unitTreasurer = got.unitTreasurer;
        _activities = got.activities;
        _categories = got.categories;
        _bankAccounts = got.bankAccounts;
        _counterparties = got.counterparties;
        _entries = got.entries;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _edit(CategoryKind kind, [Entry? entry]) async {
    final app = context.readApp;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => EntryDialog(
        kind: kind,
        entry: entry,
        activities: _activities,
        categories: _categories,
        bankAccounts: _bankAccounts,
        counterparties: _counterparties,
        save: (fields) => entry == null
            ? app.addEntry(widget.sectionId, kind, fields)
            : app.updateEntry(entry.id, fields),
        delete: entry == null ? null : () => app.deleteEntry(entry.id),
      ),
    );
    if (saved == true) await _load();
  }

  int _total(CategoryKind kind) => _entries
      .where((e) => e.kind == kind)
      .fold(0, (sum, e) => sum + e.fields.amount);

  String _categoriesText(List<EntryLine> lines) {
    String name(int? id) =>
        id == null ? 'Autre' : _categories.firstWhere((c) => c.id == id).name;
    return lines.length == 1
        ? name(lines.single.categoryId)
        : lines
              .map((l) => '${name(l.categoryId)} ${euros(l.amount)}')
              .join(' · ');
  }

  Widget _figure(String label, int cents) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        Text(euros(cents), style: Theme.of(context).textTheme.titleMedium),
      ],
    ),
  );

  /// « en espèces », « sur Compte courant ».
  String _where(int? bankAccountId) => bankAccountId == null
      ? 'en espèces'
      : 'sur ${_bankAccounts.firstWhere((a) => a.id == bankAccountId).name}';

  Widget _entryTile(Entry e) {
    final f = e.fields;
    final expense = e.kind == CategoryKind.expense;
    final activity = _activities.firstWhere((a) => a.id == f.activityId);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        expense ? Icons.remove_circle_outline : Icons.add_circle_outline,
      ),
      title: Text(f.description),
      subtitle: Text(
        [
          '${frDate(f.date)} · ${activity.name}',
          _categoriesText(f.categories),
          if (e.counterpartyName case final counterparty?)
            '${expense ? 'Avancée' : 'Due'} par $counterparty · ${f.repaidOn == null ? 'à rembourser' : 'remboursée le ${frDate(f.repaidOn!)} ${_where(f.bankAccountId)}'}'
          else
            '${expense ? 'Payée' : 'Reçue'} ${_where(f.bankAccountId)}',
        ].join('\n'),
      ),
      isThreeLine: true,
      trailing: Text(
        expense ? euros(-f.amount) : '+${euros(f.amount)}',
        style: Theme.of(context).textTheme.titleSmall,
      ),
      onTap: _canWrite ? () => _edit(e.kind, e) : null,
    );
  }

  Widget _tab(List<Widget> children) => RefreshIndicator(
    onRefresh: _load,
    child: PageBody(children: children),
  );

  @override
  Widget build(BuildContext context) {
    final section = _section;
    final year = _year;
    final expenses = _total(CategoryKind.expense);
    final income = _total(CategoryKind.income);
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            section == null || year == null
                ? 'Dépenses et recettes'
                : '${section.name} · ${year.label}',
          ),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Opérations'),
              Tab(text: 'Activités'),
              Tab(text: 'Banque'),
            ],
          ),
        ),
        body: section == null || year == null
            ? _error == null
                  ? const Center(child: CircularProgressIndicator())
                  : PageBody(children: [Text(errorText(_error!))])
            : TabBarView(
                children: [
                  _tab([
                    Row(
                      children: [
                        _figure('Dépenses', expenses),
                        _figure('Recettes', income),
                        _figure('Solde', income - expenses),
                      ],
                    ),
                    if (_canWrite) ...[
                      const SizedBox(height: 16),
                      if (_activities.isEmpty)
                        Text(
                          'Ajoutez d’abord une activité à ${section.name} pour ${year.label}, dans l’onglet « Activités » : chaque dépense ou recette est celle d’une activité.',
                        )
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton.tonalIcon(
                              icon: const Icon(Icons.remove),
                              label: const Text('Nouvelle dépense'),
                              onPressed: () => _edit(CategoryKind.expense),
                            ),
                            FilledButton.tonalIcon(
                              icon: const Icon(Icons.add),
                              label: const Text('Nouvelle recette'),
                              onPressed: () => _edit(CategoryKind.income),
                            ),
                          ],
                        ),
                    ],
                    const SizedBox(height: 16),
                    if (_entries.isEmpty)
                      Text('Aucune dépense ni recette en ${year.label}.'),
                    for (final e in _entries) _entryTile(e),
                  ]),
                  _tab([
                    SectionActivities(
                      section: section,
                      year: year,
                      activities: _activities,
                      canWrite: _canWrite,
                      onChanged: _load,
                    ),
                  ]),
                  _tab([
                    SectionBankAccounts(
                      section: section,
                      accounts: _bankAccounts,
                      unitTreasurer: _unitTreasurer,
                      onChanged: _load,
                    ),
                  ]),
                ],
              ),
      ),
    );
  }
}
