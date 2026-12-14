import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../messages.dart';
import '../scope.dart';
import '../shell.dart';
import 'balance_figures.dart';
import 'entries.dart';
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
  SectionBooks? _books;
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
        _books = got;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _edit(
    SectionBooks books,
    CategoryKind kind, [
    Entry? entry,
  ]) async {
    if (await editEntry(context, books, kind, entry)) await _load();
  }

  Widget _tab(List<Widget> children) => RefreshIndicator(
    onRefresh: _load,
    child: PageBody(children: children),
  );

  @override
  Widget build(BuildContext context) {
    final books = _books;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            books == null
                ? 'Dépenses et recettes'
                : '${books.section.name} · ${books.year.label}',
          ),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Opérations'),
              Tab(text: 'Activités'),
              Tab(text: 'Banque'),
            ],
          ),
        ),
        body: books == null
            ? _error == null
                  ? const Center(child: CircularProgressIndicator())
                  : PageBody(children: [Text(errorText(_error!))])
            : TabBarView(
                children: [
                  _tab([
                    BalanceFigures(balanceOf(books.entries)),
                    if (books.canWrite) ...[
                      const SizedBox(height: 16),
                      if (books.activities.isEmpty)
                        Text(
                          'Ajoutez d’abord une activité à ${books.section.name} pour ${books.year.label}, dans l’onglet « Activités » : chaque dépense ou recette est celle d’une activité.',
                        )
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton.tonalIcon(
                              icon: const Icon(Icons.remove),
                              label: const Text('Nouvelle dépense'),
                              onPressed: () =>
                                  _edit(books, CategoryKind.expense),
                            ),
                            FilledButton.tonalIcon(
                              icon: const Icon(Icons.add),
                              label: const Text('Nouvelle recette'),
                              onPressed: () =>
                                  _edit(books, CategoryKind.income),
                            ),
                          ],
                        ),
                    ],
                    const SizedBox(height: 16),
                    if (books.entries.isEmpty)
                      Text('Aucune dépense ni recette en ${books.year.label}.'),
                    for (final e in books.entries)
                      EntryTile(
                        books: books,
                        entry: e,
                        onTap: books.canWrite
                            ? () => _edit(books, e.kind, e)
                            : null,
                      ),
                  ]),
                  _tab([
                    SectionActivities(
                      section: books.section,
                      year: books.year,
                      activities: books.activities,
                      canWrite: books.canWrite,
                      onChanged: _load,
                    ),
                  ]),
                  _tab([
                    SectionBankAccounts(
                      section: books.section,
                      accounts: books.bankAccounts,
                      unitTreasurer: books.unitTreasurer,
                      onChanged: _load,
                    ),
                  ]),
                ],
              ),
      ),
    );
  }
}
