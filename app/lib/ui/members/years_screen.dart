import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';
import 'members_screen.dart';

/// The scout years the Compta is kept, the members are imported and the Calendrier is planned by,
/// from the latest: the administrators add them and choose the current one.
class YearsScreen extends StatefulWidget {
  const YearsScreen({super.key});

  @override
  State<YearsScreen> createState() => _YearsScreenState();
}

class _YearsScreenState extends State<YearsScreen> with ReloadsWhenBack {
  List<ScoutYear>? _years;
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
      final years = await context.readApp.scoutYears();
      if (!mounted) return;
      setState(() {
        _years = years;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _create() async {
    final years = _years!;
    final next = years.isEmpty
        ? scoutYearOf(DateTime.now())
        : years.first.startYear + 1;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _YearDialog(startYear: next),
    );
    if (saved == true) await _load();
  }

  Future<void> _makeCurrent(ScoutYear year) async {
    try {
      await context.readApp.makeScoutYearCurrent(year.id);
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _delete(ScoutYear year) async {
    if (!await confirm(
      context,
      title: 'Supprimer l’année ${year.label} ?',
      message:
          'Elle disparaîtra de la Compta de toutes les sections. Ce qui est planifié dans le Calendrier y reste.',
      action: 'Supprimer',
    )) {
      return;
    }
    if (!mounted) return;
    try {
      await context.readApp.deleteScoutYear(year.id);
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  List<Widget> _body(List<ScoutYear> years) => [
    Align(
      alignment: Alignment.centerLeft,
      child: FilledButton.icon(
        onPressed: _create,
        icon: const Icon(LineIcons.plus),
        label: const Text('Nouvelle année scoute'),
      ),
    ),
    const SizedBox(height: 8),
    Text(
      'La comptabilité et les membres vont par année scoute, de septembre à septembre. Les accès de chacun viennent de ses fonctions dans l’année en cours : importe les membres d’une année avant de la choisir. Le staff d’unité peut planifier chaque année ajoutée dans le Calendrier, qui s’ouvre toujours sur l’année de la date du jour.',
      style: Theme.of(context).textTheme.bodySmall,
    ),
    const SizedBox(height: 16),
    if (years.isEmpty) const Text('Aucune année scoute pour l’instant.'),
    for (final y in years)
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const AppIcon(AppIcons.calendarDots),
        title: Text(
          y.current
              ? 'Année scoute ${y.label} (en cours)'
              : 'Année scoute ${y.label}',
        ),
        subtitle: Text(
          '${activitiesText(y.activities!)} dans la Compta · ${membersText(y.members!)}',
        ),
        trailing: y.current
            ? null
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Choisir ${y.label} comme année en cours',
                    icon: const AppIcon(AppIcons.star),
                    onPressed: () => _makeCurrent(y),
                  ),
                  IconButton(
                    tooltip: 'Supprimer ${y.label}',
                    icon: const AppIcon(AppIcons.trash),
                    onPressed: () => _delete(y),
                  ),
                ],
              ),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final years = _years;
    return Scaffold(
      appBar: PageBar(title: const Text('Années scoutes')),
      body: years == null
          ? _error == null
                ? const Center(child: CircularProgressIndicator())
                : PageBody(children: [Text(errorText(_error!))])
          : RefreshIndicator(
              onRefresh: _load,
              child: PageBody(children: _body(years)),
            ),
    );
  }
}

class _YearDialog extends StatefulWidget {
  const _YearDialog({required this.startYear});

  final int startYear;

  @override
  State<_YearDialog> createState() => _YearDialogState();
}

class _YearDialogState extends State<_YearDialog> {
  late var _startYear = widget.startYear;
  var _busy = false;
  String? _error;

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.readApp.createScoutYear(_startYear);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('Nouvelle année scoute'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Année précédente',
                icon: const Icon(LineIcons.caretLeft),
                onPressed: () => setState(() => _startYear--),
              ),
              Expanded(
                child: Text(
                  scoutYearLabel(_startYear),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall,
                ),
              ),
              IconButton(
                tooltip: 'Année suivante',
                icon: const Icon(LineIcons.caretRight),
                onPressed: () => setState(() => _startYear++),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'De septembre $_startYear à septembre ${_startYear + 1}.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: const Text('Ajouter'),
        ),
      ],
    );
  }
}
