import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../messages.dart';
import '../scope.dart';
import '../shell.dart';
import 'balance_figures.dart';
import 'entries.dart';
import 'section_counterparties.dart';

/// A debtor's income, or a creditor's expenses, of a section's scout year: what they owe or are
/// owed, and those entries, the latest first, which its treasurers change.
class CounterpartyScreen extends StatefulWidget {
  const CounterpartyScreen({
    super.key,
    required this.sectionId,
    required this.yearId,
    required this.counterpartyId,
  });

  final int sectionId;
  final int yearId;
  final int counterpartyId;

  @override
  State<CounterpartyScreen> createState() => _CounterpartyScreenState();
}

class _CounterpartyScreenState extends State<CounterpartyScreen> {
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

  Future<void> _edit(SectionBooks books, Entry entry) async {
    if (await editEntry(context, books, entry.kind, entry: entry)) {
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final books = _books;
    final entries = [
      for (final e in books?.entries ?? const <Entry>[])
        if (e.fields.counterpartyId == widget.counterpartyId) e,
    ];
    final balance = counterpartyBalancesOf(entries).firstOrNull;
    if (books == null || balance == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Créditeur ou débiteur')),
        body: books != null
            ? PageBody(
                children: [
                  Text(
                    'Plus aucune dépense ni recette de ${books.section.name} en ${books.year.label} pour cette personne.',
                  ),
                ],
              )
            : _error == null
            ? const Center(child: CircularProgressIndicator())
            : PageBody(children: [Text(errorText(_error!))]),
      );
    }
    final income = balance.kind == CategoryKind.income;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(balance.name),
            Text(
              '${income ? 'Débiteur' : 'Créditeur'} · ${books.section.name} · ${books.year.label}',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: PageBody(
          children: [
            Figures([
              (
                label: income ? 'Dû' : 'Avancé',
                cents: balance.total,
                negativeShown: false,
              ),
              (
                label: income ? 'Reçu' : 'Remboursé',
                cents: balance.repaid,
                negativeShown: false,
              ),
              (
                label: income ? 'Reste dû' : 'Reste à rembourser',
                cents: remainingOf(balance),
                negativeShown: false,
              ),
            ]),
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                switch (entries.length) {
                  1 => '1 opération',
                  final n => '$n opérations',
                },
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.secondary,
                ),
              ),
            ),
            for (final e in entries)
              EntryTile(
                books: books,
                entry: e,
                withActivity: true,
                onTap: books.canWrite ? () => _edit(books, e) : null,
              ),
          ],
        ),
      ),
    );
  }
}
