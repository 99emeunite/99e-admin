import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/models.dart';
import '../branch_logo.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';
import 'add_invoice.dart';
import 'add_receipts.dart';
import 'balance_figures.dart';
import 'entries.dart';

/// The balance, by scout year, of each section whose books the member may read: their own
/// section's for an animateur, every section's for the unit staff, their own first.
class ComptaScreen extends StatefulWidget {
  const ComptaScreen({super.key});

  @override
  State<ComptaScreen> createState() => _ComptaScreenState();
}

class _ComptaScreenState extends State<ComptaScreen> with ReloadsWhenBack {
  List<ScoutYear>? _years;
  List<Activity> _activities = [];
  List<ComptaSection> _sections = [];
  var _unitTreasurer = false;
  var _unitStaff = false;
  var _linked = false;
  var _driveLinked = false;
  int? _yearId;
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
      final got = await context.readApp.compta();
      if (!mounted) return;
      setState(() {
        _years = got.years;
        _activities = got.activities;
        _sections = got.sections;
        _unitTreasurer = got.unitTreasurer;
        _unitStaff = got.unitStaff;
        _linked = got.linked;
        _driveLinked = got.driveLinked;
        if (!got.years.any((y) => y.id == _yearId)) {
          _yearId = got.years.where((y) => y.current).firstOrNull?.id;
        }
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _enter(
    ComptaSection c,
    ScoutYear year,
    CategoryKind kind,
  ) async {
    try {
      final books = await context.readApp.books(c.section.id, year.id);
      if (!mounted) return;
      if (await editEntry(context, books, kind)) await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _open(
    ComptaSection c,
    ScoutYear year, {
    bool receipts = false,
  }) async {
    await context.push(
      '/compta/sections/${c.section.id}/years/${year.id}${receipts ? '?tab=receipts' : ''}',
    );
    await _load();
  }

  Future<void> _addReceipts(
    ComptaSection c,
    ScoutYear year,
    ReceiptSource source,
  ) async {
    final app = context.readApp;
    if (await newReceipts(
      context,
      sectionId: c.section.id,
      driveLinked: _driveLinked,
      books: () => app.books(c.section.id, year.id),
      source: source,
      listed: () => _open(c, year, receipts: true),
    )) {
      await _load();
    }
  }

  Future<void> _addInvoice(
    ComptaSection c,
    ScoutYear year,
    ReceiptSource source,
  ) async {
    final app = context.readApp;
    if (await newInvoice(
      context,
      driveLinked: _driveLinked,
      books: () => app.books(c.section.id, year.id),
      source: source,
    )) {
      await _load();
    }
  }

  Widget _card(ComptaSection c, ScoutYear? year) {
    final theme = Theme.of(context);
    return Card.outlined(
      margin: const EdgeInsets.only(top: 8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: year == null ? null : () => _open(c, year),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  BranchLogo(c.section.branch, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.section.name,
                          style: theme.textTheme.titleMedium,
                        ),
                        Text(
                          '${c.section.branch.label} · ${c.canWrite ? 'Comptable' : 'Lecture seule'}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  if (year != null) const Icon(LineIcons.caretRight),
                ],
              ),
              if (year != null) ...[
                const SizedBox(height: 12),
                BalanceFigures(c.totals[year.id]!),
                if (c.canWrite) ...[
                  const SizedBox(height: 12),
                  if (_activities.any(
                    (a) =>
                        a.yearId == year.id &&
                        a.sectionIds.contains(c.section.id),
                  ))
                    // Four labels do not fit across a phone: the files' go below.
                    LayoutBuilder(
                      builder: (context, space) {
                        final entries = [
                          Expanded(
                            child: FilledButton.icon(
                              icon: const Icon(LineIcons.minus),
                              label: const Text('Dépense'),
                              onPressed: () =>
                                  _enter(c, year, CategoryKind.expense),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: FilledButton.icon(
                              icon: const Icon(LineIcons.plus),
                              label: const Text('Recette'),
                              onPressed: () =>
                                  _enter(c, year, CategoryKind.income),
                            ),
                          ),
                        ];
                        final files = [
                          Expanded(child: _receiptButton(c, year)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: ReceiptButton(
                              label: 'Facture',
                              filled: true,
                              expand: true,
                              onAdd: (source) => _addInvoice(c, year, source),
                            ),
                          ),
                        ];
                        return space.maxWidth < 640
                            ? Column(
                                children: [
                                  Row(children: entries),
                                  const SizedBox(height: 8),
                                  Row(children: files),
                                ],
                              )
                            : Row(
                                children: [
                                  ...entries,
                                  const SizedBox(width: 8),
                                  ...files,
                                ],
                              );
                      },
                    )
                  else ...[
                    Text(
                      'Ajoutez d’abord une activité à ${c.section.name} pour ${year.label}, dans l’onglet « Activités » de la section : chaque dépense ou recette est celle d’une activité.',
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    _receiptButton(c, year),
                  ],
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _receiptButton(ComptaSection c, ScoutYear year) => ReceiptButton(
    label: 'Ticket',
    filled: true,
    expand: true,
    onAdd: (source) => _addReceipts(c, year, source),
  );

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

  @override
  Widget build(BuildContext context) {
    final years = _years;
    if (years == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : PageBody(children: [Text(errorText(_error!))]);
    }
    final year = years.where((y) => y.id == _yearId).firstOrNull;
    final mine = [
      for (final c in _sections)
        if (c.member) c,
    ];
    final others = [
      for (final c in _sections)
        if (!c.member) c,
    ];
    return RefreshIndicator(
      onRefresh: _load,
      child: PageBody(
        children: [
          if (_sections.isEmpty && !_linked) ...[
            const Text(
              'Votre compte n’est relié à aucun membre de l’unité, la Compta ne sait donc pas encore quelle section est la vôtre. Un administrateur le relie à votre fiche dans le mode admin, onglet « Utilisateurs ».',
            ),
            if (context.app.user!.isAdmin) ...[
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  icon: const DuoIcon(DuoIcons.link),
                  label: const Text('Relier mon compte à un membre'),
                  onPressed: () => context.go('/admin/users'),
                ),
              ),
            ],
          ] else if (_sections.isEmpty)
            const Text(
              'Vous n’avez accès à la comptabilité d’aucune section. Elle est ouverte aux animateurs de leur section et au staff d’unité.',
            )
          else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final y in years)
                        ChoiceChip(
                          label: Text(y.label),
                          selected: y.id == year?.id,
                          onSelected: (_) => setState(() => _yearId = y.id),
                        ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  icon: const Icon(LineIcons.dotsThreeVertical),
                  tooltip: 'Catégories, activités communes et familles',
                  onSelected: context.go,
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: '/compta/categories',
                      child: Text('Catégories'),
                    ),
                    if (_unitTreasurer && year != null)
                      PopupMenuItem(
                        value: '/compta/years/${year.id}/activities',
                        child: const Text('Activités communes'),
                      ),
                    if (_unitStaff && year != null)
                      PopupMenuItem(
                        value: '/compta/years/${year.id}/families',
                        child: const Text('Familles'),
                      ),
                  ],
                ),
              ],
            ),
            if (year == null)
              const Text(
                'Aucune année scoute pour l’instant : un administrateur les ajoute en mode admin.',
              ),
            if (others.isEmpty || mine.isEmpty)
              for (final c in _sections) _card(c, year)
            else ...[
              _heading('Vos sections'),
              for (final c in mine) _card(c, year),
              _heading('Autres sections'),
              for (final c in others) _card(c, year),
            ],
          ],
        ],
      ),
    );
  }
}
