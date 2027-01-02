import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../data/api.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../schedule/schedule_texts.dart' show listed;
import '../scope.dart';
import '../shell.dart';
import 'activity_dialog.dart';
import 'activity_order_dialog.dart';
import 'edit_buttons.dart';

/// A scout year's common activities, each with its sections, which the unit staff's treasurers
/// alone enter and change.
class CommonActivitiesScreen extends StatefulWidget {
  const CommonActivitiesScreen({super.key, required this.yearId});

  final int yearId;

  @override
  State<CommonActivitiesScreen> createState() => _CommonActivitiesScreenState();
}

class _CommonActivitiesScreenState extends State<CommonActivitiesScreen>
    with ReloadsWhenBack {
  ScoutYear? _year;
  ScoutYear? _previous;
  List<Activity> _common = [];
  List<Section> _sections = [];
  var _unitTreasurer = false;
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
      final year = got.years.firstWhere((y) => y.id == widget.yearId);
      setState(() {
        _year = year;
        _previous = got.years
            .where((y) => y.startYear == year.startYear - 1)
            .firstOrNull;
        _common = [
          for (final a in got.activities)
            if (a.common) a,
        ];
        _sections = [for (final c in got.sections) c.section];
        _unitTreasurer = got.unitTreasurer;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  List<Activity> _of(ScoutYear year) => [
    for (final a in _common)
      if (a.yearId == year.id) a,
  ];

  Future<void> _edit(ScoutYear year, [Activity? activity]) async {
    final app = context.readApp;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => ActivityDialog(
        title: activity == null
            ? 'Nouvelle activité commune'
            : 'Modifier l’activité',
        year: year,
        activity: activity,
        sections: _sections,
        save: (name, sectionIds) => activity == null
            ? app.addCommonActivity(year.id, name, sectionIds)
            : app.updateActivity(activity.id, name, sectionIds: sectionIds),
      ),
    );
    if (saved == true) await _load();
  }

  Future<void> _order(ScoutYear year) async {
    final app = context.readApp;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => ActivityOrderDialog(
        activities: _of(year),
        hint:
            'Glisse les activités communes de ${year.label} dans l’ordre voulu. Chaque section les a dans cet ordre, avant les siennes, tant qu’elle n’a pas choisi le sien.',
        save: (ids) => app.orderCommonActivities(year.id, ids),
      ),
    );
    if (saved == true) await _load();
  }

  Future<void> _delete(Activity activity) async {
    if (activity.usedSectionIds.isNotEmpty) {
      return _split(activity, activity.usedSectionIds.toSet());
    }
    if (!await confirm(
      context,
      title: 'Supprimer l’activité ${activity.name} ?',
      message: 'Elle disparaîtra de la comptabilité de toutes ses sections.',
      action: 'Supprimer',
    )) {
      return;
    }
    if (!mounted) return;
    try {
      await context.readApp.deleteActivity(activity.id);
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      // Used since the page was loaded.
      if (e.code != 'activity_in_use') return showError(context, e);
      await _split(activity, {...(e.data['sectionIds'] as List).cast<int>()});
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  /// Offered for an activity the sections [using] have expenses or income in, which is not deleted.
  Future<void> _split(Activity activity, Set<int> using) async {
    String names(bool Function(Section) where) => listed([
      for (final s in _sections)
        if (activity.sectionIds.contains(s.id) && where(s)) s.name,
    ]);
    final used = names((s) => using.contains(s.id));
    final others = names((s) => !using.contains(s.id));
    if (!await confirm(
      context,
      title: 'Transformer l’activité ${activity.name} ?',
      message: [
        'Elle ne peut pas être supprimée : des dépenses ou des recettes y sont liées ($used).',
        using.length > 1
            ? 'À la place, elle peut devenir une activité non commune dans chacune de ces sections, avec ses dépenses et ses recettes.'
            : 'À la place, elle peut devenir une activité non commune de cette section, avec ses dépenses et ses recettes.',
        if (others.isNotEmpty)
          'Elle disparaîtra de la comptabilité des autres sections ($others).',
      ].join('\n\n'),
      action: 'Transformer',
    )) {
      return;
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await context.readApp.splitActivity(activity.id);
      await _load();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '« ${activity.name} » n’est plus une activité commune : elle reste dans les activités de $used.',
          ),
        ),
      );
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _copy(ScoutYear from, ScoutYear to) async {
    final common = _of(from);
    if (!await confirm(
      context,
      title: 'Recopier les activités communes de ${from.label} ?',
      message:
          '${common.map((a) => '« ${a.name} »').join(', ')} ${common.length > 1 ? 'seront ajoutées' : 'sera ajoutée'} à ${to.label}, avec les mêmes sections. Une activité dont le nom existe déjà dans l’une de ses sections en ${to.label} n’est pas recopiée.',
      action: 'Recopier',
    )) {
      return;
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final done = await context.readApp.copyCommonActivities(from.id, to.id);
      await _load();
      final n = done.copied.length;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            [
              n == 0
                  ? 'Aucune activité commune recopiée.'
                  : '$n activité${n > 1 ? 's communes recopiées' : ' commune recopiée'} dans ${to.label}.',
              if (done.kept.isNotEmpty)
                'Déjà là : ${done.kept.map((k) => '« $k »').join(', ')}.',
            ].join(' '),
          ),
        ),
      );
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final year = _year;
    final previous = _previous;
    return Scaffold(
      appBar: PageBar(
        title: Text(
          year == null
              ? 'Activités communes'
              : 'Activités communes · ${year.label}',
        ),
      ),
      body: year == null
          ? _error == null
                ? const Center(child: CircularProgressIndicator())
                : PageBody(children: [Text(errorText(_error!))])
          : RefreshIndicator(
              onRefresh: _load,
              child: PageBody(
                children: [
                  Text(
                    'Les activités de plusieurs sections, comme un souper d’unité : chacune les trouve parmi ses activités de ${year.label}.${_unitTreasurer ? '' : ' Les comptables du staff d’unité les définissent.'}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (_unitTreasurer) ...[
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.tonalIcon(
                          icon: const Icon(LineIcons.plus),
                          label: const Text('Nouvelle activité commune'),
                          onPressed: () => _edit(year),
                        ),
                        if (previous != null && _of(previous).isNotEmpty)
                          OutlinedButton.icon(
                            icon: const AppIcon(AppIcons.copy),
                            label: Text(
                              'Recopier les activités communes de ${previous.label}',
                            ),
                            onPressed: () => _copy(previous, year),
                          ),
                        if (_of(year).length > 1)
                          TextButton(
                            onPressed: () => _order(year),
                            child: const Text('Réordonner'),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 16),
                  if (_of(year).isEmpty)
                    Text('Aucune activité commune en ${year.label}.'),
                  for (final a in _of(year))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const AppIcon(AppIcons.circlesThree),
                      title: Text(a.name),
                      subtitle: Text(
                        [
                          [
                            for (final s in _sections)
                              if (a.sectionIds.contains(s.id)) s.name,
                          ].join(', '),
                          if (a.closedSectionIds.isNotEmpty)
                            'Clôturée pour ${[for (final s in _sections)
                              if (a.closedIn(s.id)) s.name].join(', ')}',
                        ].join('\n'),
                      ),
                      trailing: a.canEdit
                          ? editButtons(
                              a.name,
                              () => _edit(year, a),
                              () => _delete(a),
                            )
                          : null,
                    ),
                ],
              ),
            ),
    );
  }
}
