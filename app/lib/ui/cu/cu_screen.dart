import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../rich_text.dart';
import '../scope.dart';
import '../search_field.dart';
import '../shell.dart';
import '../year_bar.dart';
import 'cu_dialogs.dart';

enum _CuAction { agenda, edit, delete }

enum _DocumentAction { edit, delete }

/// The unit's councils (CU): a search among all their documents, the next one with its agenda, those
/// after it, then those over, by scout year, with their reports. The unit staff adds the councils,
/// writes the agendas and imports the documents.
class CuScreen extends StatefulWidget {
  const CuScreen({super.key});

  @override
  State<CuScreen> createState() => _CuScreenState();
}

class _CuScreenState extends State<CuScreen> with ReloadsWhenBack {
  CuPage? _page;
  int? _year;

  /// Those over in [_year].
  List<Cu>? _over;
  Object? _error;

  final _search = TextEditingController();
  Timer? _typing;

  /// Null while nothing is searched, or while the server is asked.
  List<CuFound>? _found;
  Object? _searchError;

  static const _pause = Duration(milliseconds: 300);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _typing?.cancel();
    _search.dispose();
    super.dispose();
  }

  @override
  void reload() => _load();

  Future<void> _load() async {
    final app = context.readApp;
    final asked = _year;
    try {
      final page = await app.cu();
      final year = page.years.contains(asked) ? asked : page.years.firstOrNull;
      final over = year == null ? null : await app.cuYear(year);
      // Another year may have been turned to meanwhile.
      if (!mounted || asked != _year) return;
      setState(() {
        _page = page;
        _year = year;
        _over = over;
        _error = null;
      });
    } catch (e) {
      if (mounted && asked == _year) setState(() => _error = e);
    }
  }

  Future<void> _choose(int year) async {
    setState(() {
      _year = year;
      _over = null;
    });
    await _load();
  }

  String get _query => _search.text.trim();

  void _searchChanged() {
    _typing?.cancel();
    setState(() {
      _found = null;
      _searchError = null;
    });
    if (_query.isNotEmpty) _typing = Timer(_pause, _find);
  }

  Future<void> _find() async {
    final query = _query;
    List<CuFound>? found;
    Object? error;
    try {
      found = await context.readApp.searchCu(query);
    } catch (e) {
      error = e;
    }
    // Something else may have been typed meanwhile.
    if (!mounted || query != _query) return;
    setState(() {
      _found = found;
      _searchError = error;
    });
  }

  /// Opens [form], which pops true once it saved something.
  Future<void> _open(Widget form) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => form,
    );
    if (saved == true && mounted) await _load();
  }

  Future<void> _do(Future<void> Function() write) async {
    try {
      await write();
    } catch (e) {
      if (mounted) showError(context, e);
    }
    if (mounted) await _load();
  }

  Future<void> _import(CuPage page) async {
    final files = await context.readApp.filePick.pdfs();
    if (files.isEmpty || !mounted) return;
    final heldToday = page.upcoming.firstOrNull?.day == page.today;
    final day = await showDialog<DateTime>(
      context: context,
      builder: (_) => ImportCuDialog(
        files: files,
        today: page.today,
        lastCu: heldToday ? page.today : _over?.firstOrNull?.day ?? page.today,
      ),
    );
    if (day != null) _year = scoutYearOf(day);
    // Some may have been imported before an error.
    if (mounted) await _load();
  }

  Future<void> _publish(Cu cu) async {
    final sure = await confirm(
      context,
      title: 'Publier l’ordre du jour ?',
      message:
          'Les animateurs, la Route et le staff d’unité le liront ici et recevront une notification.',
      action: 'Publier',
    );
    if (!sure || !mounted) return;
    await _do(
      () => context.readApp.saveCuAgenda(cu.day, cu.agenda, published: true),
    );
  }

  Future<void> _act(_CuAction action, Cu cu) async {
    switch (action) {
      case _CuAction.agenda:
        await _open(CuAgendaDialog(cu: cu));
      case _CuAction.edit:
        await _open(CuDialog(cu: cu, day: cu.day));
      case _CuAction.delete:
        final sure = await confirm(
          context,
          title: 'Supprimer le CU du ${frDate(cu.day)} ?',
          message: [
            'Il n’est plus annoncé',
            if (cu.agenda != null) 'et son ordre du jour est supprimé',
            if (cu.documents.isNotEmpty) 'mais ses documents restent',
          ].join(', '),
          action: 'Supprimer',
        );
        if (!sure || !mounted) return;
        await _do(() => context.readApp.deleteCu(cu.day));
    }
  }

  Future<void> _actOnDocument(_DocumentAction action, CuDocument d) async {
    switch (action) {
      case _DocumentAction.edit:
        await _open(CuDocumentDialog(document: d));
      case _DocumentAction.delete:
        final sure = await confirm(
          context,
          title: 'Supprimer « ${d.title} » ?',
          message:
              'Le document du CU du ${frDate(d.day)} quitte l’application, et son PDF va à la corbeille du Google Drive.',
          action: 'Supprimer',
        );
        if (!sure || !mounted) return;
        await _do(() => context.readApp.deleteCuDocument(d.id));
    }
  }

  Widget _document(CuPage page, CuDocument d) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
    leading: const AppIcon(AppIcons.filePdf),
    title: Text(d.title),
    subtitle: page.writes && !d.readable
        ? const Text(
            'Texte non lu : la recherche ne le trouve que par son titre',
          )
        : null,
    onTap: () => showCuDocument(context, id: d.id, day: d.day, title: d.title),
    trailing: page.writes
        ? PopupMenuButton<_DocumentAction>(
            icon: const Icon(LineIcons.dotsThreeVertical),
            tooltip: 'Actions pour ${d.title} du ${frDate(d.day)}',
            onSelected: (action) => _actOnDocument(action, d),
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: _DocumentAction.edit,
                child: Text('Modifier la date ou le titre'),
              ),
              PopupMenuItem(
                value: _DocumentAction.delete,
                child: Text('Supprimer'),
              ),
            ],
          )
        : null,
  );

  /// A council's day, hours and place, what is to do with it, and its documents. Its agenda is a row
  /// to open, or with [agendaInFull] the text itself.
  Widget _council(CuPage page, Cu cu, {bool agendaInFull = false}) {
    final theme = Theme.of(context);
    final title = cu.title;
    final about = [
      // « CU » alone says nothing more here.
      if (title != null && title.toUpperCase() != 'CU') title,
      if (cu.startsAt case final from?) 'de $from à ${cu.endsAt}',
      ?cu.place,
    ].join(' · ');
    final agenda = cu.agenda;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const AppIcon(AppIcons.calendarBlank),
          title: Text(frDayDate(cu.day), style: theme.textTheme.titleMedium),
          subtitle: about.isEmpty ? null : Text(about),
          trailing: page.writes
              ? PopupMenuButton<_CuAction>(
                  icon: const Icon(LineIcons.dotsThreeVertical),
                  tooltip: 'Actions pour le CU du ${frDate(cu.day)}',
                  onSelected: (action) => _act(action, cu),
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: _CuAction.agenda,
                      child: Text(
                        agenda == null
                            ? 'Écrire l’ordre du jour'
                            : 'Modifier l’ordre du jour',
                      ),
                    ),
                    if (!cu.inCalendar) ...[
                      PopupMenuItem(
                        value: _CuAction.edit,
                        child: Text(
                          cu.added ? 'Modifier le CU' : 'Changer la date',
                        ),
                      ),
                      if (cu.added)
                        const PopupMenuItem(
                          value: _CuAction.delete,
                          child: Text('Supprimer le CU'),
                        ),
                    ],
                  ],
                )
              : null,
        ),
        if (agenda == null && agendaInFull)
          Text(
            page.writes
                ? 'Pas encore d’ordre du jour.'
                : 'L’ordre du jour n’est pas encore publié.',
          )
        else if (agenda != null && agendaInFull) ...[
          Text('Ordre du jour', style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          // It keeps the text it was made with.
          RichTextView(agenda, key: ValueKey(agenda)),
        ] else if (agenda != null)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            leading: const AppIcon(AppIcons.listBullets),
            title: const Text('Ordre du jour'),
            onTap: () => showCuAgenda(context, day: cu.day, agenda: agenda),
          ),
        if (agenda != null && !cu.agendaPublished) ...[
          const SizedBox(height: 8),
          Text(
            'Brouillon : seuls le staff d’unité et les administrateurs voient cet ordre du jour.',
            style: theme.textTheme.bodySmall,
          ),
        ],
        if (page.writes && agendaInFull) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (agenda != null && !cu.agendaPublished)
                FilledButton(
                  onPressed: () => _publish(cu),
                  child: const Text('Publier l’ordre du jour'),
                ),
              OutlinedButton.icon(
                icon: const AppIcon(AppIcons.pencilSimple),
                label: Text(
                  agenda == null
                      ? 'Écrire l’ordre du jour'
                      : 'Modifier l’ordre du jour',
                ),
                onPressed: () => _act(_CuAction.agenda, cu),
              ),
            ],
          ),
        ] else if (page.writes && agenda != null && !cu.agendaPublished)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => _publish(cu),
              child: const Text('Publier l’ordre du jour'),
            ),
          ),
        for (final d in cu.documents) _document(page, d),
      ],
    );
  }

  Widget _result(CuFound f) {
    final theme = Theme.of(context);
    final document = f.document;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      leading: AppIcon(
        document == null ? AppIcons.listBullets : AppIcons.filePdf,
      ),
      title: Text(
        'CU du ${frDate(f.day)} · ${document?.title ?? 'Ordre du jour'}',
      ),
      subtitle: f.excerpt.isEmpty
          ? null
          : Text.rich(
              TextSpan(
                children: [
                  for (final part in f.excerpt)
                    TextSpan(
                      text: part.text,
                      style: part.found
                          ? TextStyle(
                              fontWeight: FontWeight.bold,
                              color: theme.colorScheme.onSurface,
                            )
                          : null,
                    ),
                ],
              ),
            ),
      onTap: () => document == null
          ? showCuAgenda(context, day: f.day, agenda: f.agenda!)
          : showCuDocument(
              context,
              id: document.id,
              day: f.day,
              title: document.title,
            ),
    );
  }

  List<Widget> _results() => switch ((_found, _searchError)) {
    (_, final error?) => [Text(errorText(error))],
    (null, _) => [const Center(child: CircularProgressIndicator())],
    ([], _) => [const Text('Aucun document ne correspond.')],
    (final found?, _) => [for (final f in found) _result(f)],
  };

  List<Widget> _councils(CuPage page) {
    final theme = Theme.of(context);
    final over = _over;
    final next = page.upcoming.firstOrNull;
    return [
      Text('Prochain CU', style: theme.textTheme.titleLarge),
      if (page.calendarFailed)
        Text(
          'Google Agenda ne répond pas : les CU de l’agenda des réunions manquent ici.',
          style: TextStyle(color: theme.colorScheme.error),
        ),
      if (next == null)
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text('Aucun CU n’est prévu pour l’instant.'),
        )
      else
        _council(page, next, agendaInFull: true),
      if (page.upcoming.length > 1) ...[
        const SizedBox(height: 24),
        Text('CU suivants', style: theme.textTheme.titleLarge),
        for (final cu in page.upcoming.skip(1)) _council(page, cu),
      ],
      if (page.writes) ...[
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            icon: const Icon(LineIcons.plus),
            label: const Text('Ajouter un CU'),
            onPressed: () => _open(CuDialog(day: page.today)),
          ),
        ),
      ],
      const SizedBox(height: 24),
      Text('Documents', style: theme.textTheme.titleLarge),
      const SizedBox(height: 8),
      if (page.writes) ...[
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            icon: const AppIcon(AppIcons.fileArrowUp),
            label: const Text('Importer des PDF'),
            onPressed: page.driveLinked ? () => _import(page) : null,
          ),
        ),
        if (!page.driveLinked)
          Text(
            'Les documents vont dans le Google Drive de l’unité, et aucun n’est relié : un administrateur en relie un dans le mode admin, sous « Connexions ».',
            style: theme.textTheme.bodySmall,
          ),
        const SizedBox(height: 16),
      ],
      YearBar(
        years: page.years,
        year: _year!,
        current: scoutYearOf(page.today),
        label: scoutYearLabel,
        onShow: _choose,
      ),
      const SizedBox(height: 8),
      if (over == null)
        _error == null
            ? const Center(child: CircularProgressIndicator())
            : Text(errorText(_error!))
      else if (over.isEmpty)
        const Text('Aucun CU passé cette année scoute.')
      else
        for (final cu in over) _council(page, cu),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    if (page == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : PageBody(children: [Text(errorText(_error!))]);
    }
    if (!page.reads) {
      return PageBody(
        children: [
          Text(
            page.linked
                ? 'Les rapports des Conseils d’Unité (CU) sont ouverts aux animateurs, à la Route et au staff d’unité.'
                : 'Ton compte n’est relié à aucun membre de l’unité, le module CU ne sait donc pas encore si tu es animateur. Un administrateur le relie à ta fiche dans le mode admin, onglet « Utilisateurs ».',
          ),
        ],
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: PageBody(
        children: [
          SearchField(
            _search,
            label: 'Rechercher dans tous les documents',
            onChanged: _searchChanged,
          ),
          const SizedBox(height: 16),
          if (_query.isEmpty) ..._councils(page) else ..._results(),
        ],
      ),
    );
  }
}
