import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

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
/// close it, and move to another activity or delete several at once.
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

  /// The ids of the entries ticked, null while the treasurer is not selecting any.
  Set<int>? _ticked;
  var _busy = false;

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

  void _tick(List<Entry> entries, {required bool on}) => setState(() {
    final ids = {for (final e in entries) e.id};
    final ticked = _ticked ?? const {};
    _ticked = on ? ticked.union(ids) : ticked.difference(ids);
  });

  /// Does [change] to the entries ticked, then says it is [done].
  Future<void> _changeTicked(
    Future<void> Function() change,
    String done,
  ) async {
    setState(() => _busy = true);
    try {
      await change();
      if (!mounted) return;
      setState(() => _ticked = null);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    // After a refusal too: someone may have changed or deleted one of them since.
    if (mounted) await _load();
  }

  Future<void> _moveTicked(
    SectionBooks books,
    List<Entry> entries,
    List<Activity> targets,
  ) async {
    final target = await showDialog<Activity>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text('Déplacer ${operationsText(entries.length)} vers…'),
        children: [
          for (final a in targets)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, a),
              child: Text(a.name),
            ),
        ],
      ),
    );
    if (target == null || !mounted) return;
    final app = context.readApp;
    await _changeTicked(
      () => app.moveEntries(books.section.id, [
        for (final e in entries) e.id,
      ], target.id),
      '${operationsText(entries.length)} ${entries.length > 1 ? 'déplacées' : 'déplacée'} vers ${target.name}.',
    );
  }

  Future<void> _deleteTicked(SectionBooks books, List<Entry> entries) async {
    final one = entries.length == 1;
    final expenses = entries
        .where((e) => e.kind == CategoryKind.expense)
        .length;
    final income = entries.length - expenses;
    final what = one
        ? '« ${entries.single.fields.description} »'
        : [
            if (expenses > 0) '$expenses dépense${expenses > 1 ? 's' : ''}',
            if (income > 0) '$income recette${income > 1 ? 's' : ''}',
          ].join(' et ');
    if (!await confirm(
      context,
      title: 'Supprimer ${operationsText(entries.length)} ?',
      message: [
        '$what ${one ? 'disparaîtra' : 'disparaîtront'} de la comptabilité de la section.',
        if (entries.any((e) => e.invoice))
          'Les pages des factures resteront parmi les tickets.',
      ].join(' '),
      action: 'Supprimer',
    )) {
      return;
    }
    if (!mounted) return;
    final app = context.readApp;
    await _changeTicked(
      () =>
          app.deleteEntries(books.section.id, [for (final e in entries) e.id]),
      '${operationsText(entries.length)} ${one ? 'supprimée' : 'supprimées'}.',
    );
  }

  /// In place of the activity's bar while its treasurer selects entries.
  PageBar _selectionBar(
    SectionBooks books,
    Activity activity,
    List<Entry> ticked,
  ) {
    final targets = [
      for (final a in openActivities(books))
        if (a.id != activity.id) a,
    ];
    final ready = ticked.isNotEmpty && !_busy;
    return PageBar(
      leading: IconButton(
        tooltip: 'Terminer la sélection',
        icon: const Icon(LineIcons.x),
        onPressed: () => setState(() => _ticked = null),
      ),
      title: Text(
        '${ticked.length} sélectionnée${ticked.length > 1 ? 's' : ''}',
      ),
      actions: [
        IconButton(
          tooltip: targets.isEmpty
              ? 'Aucune autre activité ouverte où déplacer'
              : 'Déplacer vers une autre activité',
          icon: const DuoIcon(DuoIcons.folderOpen),
          onPressed: ready && targets.isNotEmpty
              ? () => _moveTicked(books, ticked, targets)
              : null,
        ),
        IconButton(
          tooltip: 'Supprimer',
          icon: const DuoIcon(DuoIcons.trash),
          onPressed: ready ? () => _deleteTicked(books, ticked) : null,
        ),
      ],
    );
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
        appBar: PageBar(title: const Text('Activité')),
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
    final selectable = books.canWrite && !activity.closedIn(books.section.id)
        ? EntrySelection.among(entries)
        : const <Entry>[];
    final selecting = _ticked != null && selectable.isNotEmpty;
    final ticked = [
      for (final e in selectable)
        if (selecting && _ticked!.contains(e.id)) e,
    ];
    final page = Scaffold(
      appBar: selecting
          ? _selectionBar(books, activity, ticked)
          : PageBar(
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
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      entries.isEmpty
                          ? 'Aucune dépense ni recette'
                          : operationsText(entries.length),
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: theme.colorScheme.secondary,
                      ),
                    ),
                  ),
                  if (selecting)
                    TextButton(
                      onPressed: () => _tick(
                        selectable,
                        on: ticked.length < selectable.length,
                      ),
                      child: Text(
                        ticked.length < selectable.length
                            ? 'Tout sélectionner'
                            : 'Tout désélectionner',
                      ),
                    )
                  else if (selectable.isNotEmpty)
                    TextButton(
                      onPressed: () => _tick(const [], on: true),
                      child: const Text('Sélectionner'),
                    ),
                ],
              ),
            ),
            for (final t in entryTiles(
              books,
              entries,
              withActivity: false,
              edit: books.canWrite
                  ? (e) => _edit(books, e.kind, entry: e)
                  : null,
              selection: selectable.isEmpty
                  ? null
                  : EntrySelection(
                      ids: selecting ? _ticked : null,
                      tick: _tick,
                    ),
            ))
              t.tile,
          ],
        ),
      ),
    );
    return PopScope(
      canPop: !selecting,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) setState(() => _ticked = null);
      },
      child: page,
    );
  }
}
