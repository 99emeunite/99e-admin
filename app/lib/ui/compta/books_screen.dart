import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../messages.dart';
import '../scope.dart';
import '../shell.dart';
import 'balance_figures.dart';
import 'category_breakdown.dart';
import 'entries.dart';
import 'section_activities.dart';
import 'section_bank_accounts.dart';
import 'section_counterparties.dart';
import 'section_receipts.dart';
import 'transfers.dart';

/// A section's page for a scout year, under tabs: its activities that year, each with its balance;
/// its expenses and income and its transfers, the latest first, which its treasurers enter; how
/// they split among the categories; its receipts; its bank accounts; its debtors and creditors.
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
  var _shown = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Back from an activity's page, which may have changed the books, even when its address was
  /// opened directly.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shown = ModalRoute.isCurrentOf(context)!;
    if (shown && !_shown) _load();
    _shown = shown;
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
    if (await editEntry(context, books, kind, entry: entry)) await _load();
  }

  Future<void> _transfer(SectionBooks books, [Transfer? transfer]) async {
    if (await editTransfer(context, books, transfer: transfer)) await _load();
  }

  /// The latest first; on one day, the expenses and income before the transfers.
  List<Widget> _operations(SectionBooks books) {
    final tiles = [
      ...entryTiles(
        books,
        books.entries,
        withActivity: true,
        edit: books.canWrite ? (e) => _edit(books, e.kind, e) : null,
      ),
      for (final t in books.transfers)
        (
          date: t.fields.date,
          tile: TransferTile(
            books: books,
            transfer: t,
            onTap: books.canWrite ? () => _transfer(books, t) : null,
          ),
        ),
    ];
    final order = tiles.indexed.toList()
      ..sort((a, b) {
        final byDate = b.$2.date.compareTo(a.$2.date);
        return byDate != 0 ? byDate : a.$1.compareTo(b.$1);
      });
    return [for (final (_, t) in order) t.tile];
  }

  Widget _tab(List<Widget> children) => RefreshIndicator(
    onRefresh: _load,
    child: PageBody(children: children),
  );

  @override
  Widget build(BuildContext context) {
    final books = _books;
    final narrow = MediaQuery.sizeOf(context).width < 600;
    return DefaultTabController(
      length: 6,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            books == null
                ? 'Dépenses et recettes'
                : '${books.section.name} · ${books.year.label}',
          ),
          // Six names do not fit across a phone at the width a sixth of it leaves each.
          bottom: TabBar(
            isScrollable: narrow,
            tabAlignment: narrow ? TabAlignment.start : null,
            labelPadding: narrow
                ? const EdgeInsets.symmetric(horizontal: 12)
                : null,
            tabs: const [
              Tab(text: 'Activités'),
              Tab(text: 'Opérations'),
              Tab(text: 'Catégories'),
              Tab(text: 'Tickets'),
              Tab(text: 'Banque'),
              Tab(text: 'Tiers'),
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
                    BalanceFigures(
                      balanceOf(books.entries),
                      outstanding: outstandingOf(books.entries),
                    ),
                    if (books.canWrite && openActivities(books).isNotEmpty) ...[
                      const SizedBox(height: 16),
                      EntryButtons(enter: (kind) => _edit(books, kind)),
                    ],
                    SectionActivities(books: books, onChanged: _load),
                  ]),
                  _tab([
                    BalanceFigures(
                      balanceOf(books.entries),
                      outstanding: outstandingOf(books.entries),
                    ),
                    if (books.canWrite) ...[
                      const SizedBox(height: 16),
                      if (books.activities.isEmpty)
                        Text(
                          'Ajoutez d’abord une activité à ${books.section.name} pour ${books.year.label}, dans l’onglet « Activités » : chaque dépense ou recette est celle d’une activité.',
                        )
                      else if (openActivities(books).isEmpty)
                        Text(
                          'Les activités de ${books.section.name} en ${books.year.label} sont toutes clôturées : ajoutez-en une, ou rouvrez-en une, pour y entrer une dépense ou une recette.',
                        ),
                      if (openActivities(books).isNotEmpty ||
                          books.bankAccounts.isNotEmpty) ...[
                        if (openActivities(books).isEmpty)
                          const SizedBox(height: 8),
                        EntryButtons(
                          enter: openActivities(books).isEmpty
                              ? null
                              : (kind) => _edit(books, kind),
                          // From or to one of its accounts at least.
                          transfer: books.bankAccounts.isEmpty
                              ? null
                              : () => _transfer(books),
                        ),
                      ],
                    ],
                    const SizedBox(height: 16),
                    if (books.entries.isEmpty && books.transfers.isEmpty)
                      Text('Aucune opération en ${books.year.label}.'),
                    ..._operations(books),
                  ]),
                  _tab([
                    BalanceFigures(balanceOf(books.entries)),
                    if (books.entries.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Text(
                          'Aucune dépense ni recette en ${books.year.label}.',
                        ),
                      ),
                    CategoryBreakdown(books: books, entries: books.entries),
                  ]),
                  SectionReceipts(books: books, onChanged: _load),
                  _tab([
                    SectionBankAccounts(
                      section: books.section,
                      accounts: books.bankAccounts,
                      balances: books.balances,
                      balancesOn: books.balancesOn,
                      cashOpeningBalance: books.cashOpeningBalance,
                      unitTreasurer: books.unitTreasurer,
                      onChanged: _load,
                    ),
                  ]),
                  _tab([SectionCounterparties(books: books)]),
                ],
              ),
      ),
    );
  }
}
