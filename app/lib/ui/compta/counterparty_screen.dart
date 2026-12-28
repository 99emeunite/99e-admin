import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';
import 'balance_figures.dart';
import 'entries.dart';
import 'reminder_dialog.dart';

/// Someone's income and expenses of a section's scout year, once whether they owe it, are owed or
/// both: what they owe and are owed, and those entries, the latest first, which its treasurers
/// change and send them a reminder of. The unit staff also sees theirs of the other sections. Any of
/// their counterparties stands for them.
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

class _CounterpartyScreenState extends State<CounterpartyScreen>
    with ReloadsWhenBack {
  SectionBooks? _books;

  /// For the section's treasurers; null for anyone else.
  Reminder? _reminder;

  /// Of the other sections, for the unit staff; empty for anyone else.
  List<UnitEntry> _elsewhere = const [];
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void reload() => _load();

  Future<void> _load() async {
    final app = context.readApp;
    try {
      final got = await app.books(widget.sectionId, widget.yearId);
      final reminder = got.canWrite && _partyIn(got) != null
          ? await app.reminder(
              widget.sectionId,
              widget.yearId,
              widget.counterpartyId,
            )
          : null;
      final elsewhere = got.unitStaff
          ? await app.partyEntries(widget.yearId, widget.counterpartyId)
          : const <UnitEntry>[];
      if (!mounted) return;
      setState(() {
        _books = got;
        _reminder = reminder;
        _elsewhere = [
          for (final e in elsewhere)
            if (e.sectionId != widget.sectionId) e,
        ];
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// The person [CounterpartyScreen.counterpartyId] is, as [books] know them; null without an entry
  /// of theirs.
  int? _partyIn(SectionBooks books) => books.entries
      .where(
        (e) =>
            e.fields.counterpartyId == widget.counterpartyId ||
            e.partyId == widget.counterpartyId,
      )
      .firstOrNull
      ?.partyId;

  Future<void> _edit(SectionBooks books, Entry entry) async {
    if (await editEntry(context, books, entry.kind, entry: entry)) {
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final books = _books;
    final reminder = _reminder;
    final party = books == null ? null : _partyIn(books);
    final entries = [
      for (final e in books?.entries ?? const <Entry>[])
        if (party != null && e.partyId == party) e,
    ];
    final balance = partyBalancesOf(entries).firstOrNull;
    if (books == null || balance == null) {
      return Scaffold(
        appBar: PageBar(title: const Text('Créditeur ou débiteur')),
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
    final owes = balance.income.count > 0;
    final owed = balance.expenses.count > 0;
    final invoiced = entries.any((e) => e.invoice);
    final elsewhere = outstandingOf(_elsewhere.map((e) => e.entry));
    return Scaffold(
      appBar: PageBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(balance.name),
            Text(
              '${owes ? (owed ? 'Débiteur et créditeur' : 'Débiteur') : 'Créditeur'} · ${books.section.name} · ${books.year.label}',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: PageBody(
          children: [
            if (owes)
              Figures([
                (
                  label: 'Dû',
                  cents: balance.income.total,
                  negativeShown: false,
                ),
                (
                  label: 'Reçu',
                  cents: balance.income.repaid,
                  negativeShown: false,
                ),
                (
                  label: 'Reste dû',
                  cents: remainingOf(balance.income),
                  negativeShown: false,
                ),
              ]),
            if (owes && owed) const SizedBox(height: 12),
            if (owed)
              Figures([
                (
                  label: invoiced ? 'Dû par la section' : 'Avancé',
                  cents: balance.expenses.total,
                  negativeShown: false,
                ),
                (
                  label: invoiced ? 'Payé' : 'Remboursé',
                  cents: balance.expenses.repaid,
                  negativeShown: false,
                ),
                (
                  label: invoiced ? 'Non payé' : 'Reste à rembourser',
                  cents: remainingOf(balance.expenses),
                  negativeShown: false,
                ),
              ]),
            if (reminder != null) ...[
              if (reminder.mail && reminder.preview != null)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        if (await remind(
                          context,
                          books,
                          widget.counterpartyId,
                          balance.name,
                          reminder,
                        )) {
                          await _load();
                        }
                      },
                      icon: const AppIcon(AppIcons.paperPlaneTilt),
                      label: const Text('Envoyer un récapitulatif'),
                    ),
                  ),
                ),
              for (final s in reminder.sent)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'Récapitulatif envoyé le ${frDate(s.sentAt)} à ${s.to.join(', ')}, par ${s.sentBy ?? 'un compte supprimé'}',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
            ],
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
            if (_elsewhere.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.only(top: 24, bottom: 8),
                child: Text(
                  'Dans les autres sections',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: theme.colorScheme.secondary,
                  ),
                ),
              ),
              Figures([
                (
                  label: 'À recevoir',
                  cents: elsewhere.due,
                  negativeShown: false,
                ),
                (
                  label: 'Non payé',
                  cents: elsewhere.toRepay,
                  negativeShown: false,
                ),
              ]),
              for (final e in _elsewhere)
                UnitEntryTile(
                  e,
                  onTap: () async {
                    await context.push(
                      '/compta/sections/${e.sectionId}/years/${widget.yearId}/counterparties/${widget.counterpartyId}',
                    );
                    await _load();
                  },
                ),
            ],
          ],
        ),
      ),
    );
  }
}
