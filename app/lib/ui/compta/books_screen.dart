import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';
import 'add_invoice.dart';
import 'add_receipts.dart';
import 'balance_figures.dart';
import 'books_pdf.dart';
import 'category_breakdown.dart';
import 'entries.dart';
import 'section_activities.dart';
import 'section_bank_accounts.dart';
import 'section_counterparties.dart';
import 'section_receipts.dart';
import 'transfers.dart';

/// A section's page for a scout year, under tabs: its activities that year, each with its balance,
/// and its deposits, withdrawals and transfers, which its treasurers enter there with its expenses
/// and income; how these split among the categories; its receipts; its bank accounts; its debtors
/// and creditors.
class BooksScreen extends StatefulWidget {
  const BooksScreen({
    super.key,
    required this.sectionId,
    required this.yearId,
    this.receipts = false,
  });

  final int sectionId;
  final int yearId;

  /// Opens on the « Tickets » tab.
  final bool receipts;

  static const receiptsTab = 2;

  @override
  State<BooksScreen> createState() => _BooksScreenState();
}

class _BooksScreenState extends State<BooksScreen> with ReloadsWhenBack {
  SectionBooks? _books;
  Object? _error;
  var _shown = true;
  var _exporting = false;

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

  @override
  void reload() => _load();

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

  Future<void> _addReceipts(
    SectionBooks books,
    ReceiptSource source,
    TabController tabs,
  ) async {
    if (await newReceipts(
      context,
      sectionId: books.section.id,
      driveLinked: books.driveLinked,
      books: () async => books,
      source: source,
      listed: () => tabs.animateTo(BooksScreen.receiptsTab),
    )) {
      await _load();
    }
  }

  Future<void> _addInvoice(SectionBooks books, ReceiptSource source) async {
    if (await newInvoice(
      context,
      driveLinked: books.driveLinked,
      books: () async => books,
      source: source,
    )) {
      await _load();
    }
  }

  Future<void> _export({required bool detailed}) async {
    final app = context.readApp;
    setState(() => _exporting = true);
    try {
      final books = await app.books(widget.sectionId, widget.yearId);
      final asOf = app.keptSince ?? DateTime.now();
      final pdf = await booksPdf(books, asOf: asOf, detailed: detailed);
      // A section's name may hold what a file's cannot.
      final section = books.section.name.replaceAll(
        RegExp(r'[\\/:*?"<>|]'),
        '-',
      );
      await app.filePick.savePdf(
        'Compta $section ${books.year.label}${detailed ? ' détaillé' : ''} - ${isoDate(asOf)}.pdf',
        pdf,
      );
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Widget _heading(String text) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.secondary,
        ),
      ),
    );
  }

  /// Its invoices still to pay, whatever their activity.
  List<Widget> _invoices(SectionBooks books) {
    final unpaid = unpaidInvoices(books.entries);
    return [
      if (unpaid.isNotEmpty) _heading('Factures non payées'),
      for (final e in unpaid)
        EntryTile(
          books: books,
          entry: e,
          withActivity: true,
          onTap: books.canWrite ? () => _edit(books, e.kind, e) : null,
        ),
    ];
  }

  /// Its deposits, withdrawals and transfers, which belong to no activity, the latest first.
  List<Widget> _transfers(SectionBooks books) {
    if (books.transfers.isEmpty) return const [];
    return [
      _heading('Dépôts et retraits'),
      for (final t in books.transfers)
        TransferTile(
          books: books,
          transfer: t,
          onTap: books.canWrite ? () => _transfer(books, t) : null,
        ),
    ];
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
      length: 5,
      initialIndex: widget.receipts ? BooksScreen.receiptsTab : 0,
      child: Scaffold(
        appBar: PageBar(
          // Smaller on a phone rather than cut before the year.
          title: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              books == null
                  ? 'Dépenses et recettes'
                  : '${books.section.name} · ${books.year.label}',
            ),
          ),
          actions: [
            if (books != null)
              PopupMenuButton<bool>(
                tooltip: 'Exporter en PDF',
                icon: const AppIcon(AppIcons.filePdf),
                enabled: !_exporting,
                onSelected: (detailed) => _export(detailed: detailed),
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: false,
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('Résumé'),
                      subtitle: Text(
                        'Une ligne pour une recette due par plusieurs membres',
                      ),
                    ),
                  ),
                  PopupMenuItem(
                    value: true,
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('Détaillé'),
                      subtitle: Text('Une ligne par membre'),
                    ),
                  ),
                ],
              ),
          ],
          // Five names do not fit across a phone at the width a fifth of it leaves each.
          bottom: TabBar(
            isScrollable: narrow,
            tabAlignment: narrow ? TabAlignment.start : null,
            labelPadding: narrow
                ? const EdgeInsets.symmetric(horizontal: 12)
                : null,
            tabs: const [
              Tab(text: 'Activités'),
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
                    if (books.canWrite) ...[
                      const SizedBox(height: 16),
                      Builder(
                        builder: (context) => EntryButtons(
                          enter: openActivities(books).isEmpty
                              ? null
                              : (kind) => _edit(books, kind),
                          // From or to one of its accounts at least.
                          transfer: books.bankAccounts.isEmpty
                              ? null
                              : () => _transfer(books),
                          addReceipt: (source) => _addReceipts(
                            books,
                            source,
                            DefaultTabController.of(context),
                          ),
                          addInvoice: openActivities(books).isEmpty
                              ? null
                              : (source) => _addInvoice(books, source),
                        ),
                      ),
                    ],
                    ..._invoices(books),
                    SectionActivities(books: books, onChanged: _load),
                    ..._transfers(books),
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
                      openStatements: books.canWrite || books.unitTreasurer
                          ? (account) => context.push(
                              '/compta/sections/${widget.sectionId}/years/${widget.yearId}/bank-accounts/${account.id}',
                            )
                          : null,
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
