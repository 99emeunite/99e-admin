import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';
import 'activity_dialog.dart';
import 'add_invoice.dart';
import 'add_receipts.dart';
import 'balance_figures.dart';
import 'category_breakdown.dart';
import 'edit_buttons.dart';
import 'entries.dart';

/// An activity of a section's scout year: its income, expenses and balance, how they split among the
/// categories, and its expenses and income, the latest first, which its treasurers enter until they
/// close it.
class ActivityScreen extends StatefulWidget {
  const ActivityScreen({
    super.key,
    required this.sectionId,
    required this.yearId,
    required this.activityId,
  });

  final int sectionId;
  final int yearId;
  final int activityId;

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> with ReloadsWhenBack {
  SectionBooks? _books;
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

  Future<void> _rename(SectionBooks books, Activity activity) async {
    final app = context.readApp;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => ActivityDialog(
        title: 'Modifier l’activité',
        year: books.year,
        activity: activity,
        save: (name, _) => app.updateActivity(activity.id, name),
      ),
    );
    if (saved == true) await _load();
  }

  Future<void> _delete(SectionBooks books, Activity activity) async {
    if (!await confirm(
      context,
      title: 'Supprimer l’activité ${activity.name} ?',
      message:
          'Elle disparaîtra de la comptabilité de la section ${books.section.name}.',
      action: 'Supprimer',
    )) {
      return;
    }
    if (!mounted) return;
    try {
      await context.readApp.deleteActivity(activity.id);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _close(
    SectionBooks books,
    Activity activity, {
    required bool closed,
  }) async {
    if (closed &&
        !await confirm(
          context,
          title: 'Clôturer l’activité ${activity.name} ?',
          message: [
            'Plus aucune dépense ni recette de ${books.section.name} n’y sera ajoutée, modifiée ou supprimée : seules les dates de paiement de ses recettes et de ses factures, et de remboursement de ses créditeurs, pourront encore être notées. Vous pourrez la rouvrir.',
            if (activity.common)
              'Les autres sections de cette activité commune ne sont pas concernées.',
          ].join(' '),
          action: 'Clôturer',
        )) {
      return;
    }
    if (!mounted) return;
    try {
      await context.readApp.closeActivity(
        books.section.id,
        activity.id,
        closed: closed,
      );
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _edit(
    SectionBooks books,
    CategoryKind kind, {
    Entry? entry,
    Activity? activity,
  }) async {
    if (await editEntry(
      context,
      books,
      kind,
      entry: entry,
      activity: activity,
    )) {
      await _load();
    }
  }

  Future<void> _addInvoice(
    SectionBooks books,
    Activity activity,
    ReceiptSource source,
  ) async {
    if (await newInvoice(
      context,
      driveLinked: books.driveLinked,
      books: () async => books,
      source: source,
      activity: activity,
    )) {
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final books = _books;
    final activity = books?.activities
        .where((a) => a.id == widget.activityId)
        .firstOrNull;
    if (books == null || activity == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Activité')),
        body: books != null
            ? const PageBody(children: [Text('Cette activité n’existe plus.')])
            : _error == null
            ? const Center(child: CircularProgressIndicator())
            : PageBody(children: [Text(errorText(_error!))]),
      );
    }
    final entries = [
      for (final e in books.entries)
        if (e.fields.activityId == activity.id) e,
    ];
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(activity.name),
            Text(
              '${books.section.name} · ${books.year.label}',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          if (activity.canEdit && !activity.common)
            editButtons(
              activity.name,
              () => _rename(books, activity),
              () => _delete(books, activity),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: PageBody(
          children: [
            BalanceFigures(
              balanceOf(entries),
              outstanding: outstandingOf(entries),
            ),
            if (activity.closedIn(books.section.id))
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const DuoIcon(DuoIcons.lock),
                title: const Text('Activité clôturée'),
                subtitle: const Text(
                  'Ses dépenses et recettes ne changent plus, sauf les dates de paiement de ses recettes et de ses factures, et de remboursement de ses créditeurs.',
                ),
                trailing: books.canWrite
                    ? TextButton(
                        onPressed: () => _close(books, activity, closed: false),
                        child: const Text('Rouvrir'),
                      )
                    : null,
              )
            else if (books.canWrite) ...[
              const SizedBox(height: 16),
              EntryButtons(
                enter: (kind) => _edit(books, kind, activity: activity),
                addInvoice: (source) => _addInvoice(books, activity, source),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const DuoIcon(DuoIcons.lock),
                  label: const Text('Clôturer l’activité'),
                  onPressed: () => _close(books, activity, closed: true),
                ),
              ),
            ],
            CategoryBreakdown(books: books, entries: entries),
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                switch (entries.length) {
                  0 => 'Aucune dépense ni recette',
                  1 => '1 opération',
                  final n => '$n opérations',
                },
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.secondary,
                ),
              ),
            ),
            for (final t in entryTiles(
              books,
              entries,
              withActivity: false,
              edit: books.canWrite
                  ? (e) => _edit(books, e.kind, entry: e)
                  : null,
            ))
              t.tile,
          ],
        ),
      ),
    );
  }
}
