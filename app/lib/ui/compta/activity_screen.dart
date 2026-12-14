import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../messages.dart';
import '../scope.dart';
import '../shell.dart';
import 'activity_dialog.dart';
import 'balance_figures.dart';
import 'edit_buttons.dart';
import 'entries.dart';

/// An activity of a section's scout year: its income, expenses and balance, and its expenses and
/// income, the latest first, which its treasurers enter.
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

class _ActivityScreenState extends State<ActivityScreen> {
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
            if (activity.common)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(
                  'Activité commune : elle ne compte ici que les dépenses et recettes de ${books.section.name}.',
                ),
              ),
            BalanceFigures(balanceOf(entries)),
            if (books.canWrite) ...[
              const SizedBox(height: 16),
              EntryButtons(
                enter: (kind) => _edit(books, kind, activity: activity),
              ),
            ],
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                switch (entries.length) {
                  0 => 'Aucune dépense ni recette',
                  1 => '1 opération',
                  final n => '$n opérations',
                },
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
            for (final e in entries)
              EntryTile(
                books: books,
                entry: e,
                withActivity: false,
                onTap: books.canWrite
                    ? () => _edit(books, e.kind, entry: e)
                    : null,
              ),
          ],
        ),
      ),
    );
  }
}
