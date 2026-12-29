import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';
import 'camp_dialogs.dart';
import 'camp_timetable.dart';

enum _CampAction { edit, delete }

/// A camp: its days, each with what is planned at each hour, and its day types, timetables to copy
/// onto the days chosen.
class CampScreen extends StatefulWidget {
  const CampScreen({super.key, required this.campId});

  final int campId;

  @override
  State<CampScreen> createState() => _CampScreenState();
}

class _CampScreenState extends State<CampScreen> with ReloadsWhenBack {
  CampPlanning? _planning;
  Object? _error;

  /// The one whose activities are shown.
  DateTime? _day;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void reload() => _load();

  Future<void> _load() async {
    try {
      final planning = await context.readApp.camp(widget.campId);
      if (!mounted) return;
      setState(() {
        _planning = planning;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Opens [form], which pops true once it saved something.
  Future<void> _open(Widget form) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => form,
    );
    if (saved == true && mounted) await _load();
  }

  Future<void> _act(_CampAction action, CampPlanning p) async {
    switch (action) {
      case _CampAction.edit:
        await _open(
          CampDialog(
            camp: p.camp,
            today: p.today,
            sections: p.sections,
            decides: p.decides,
            planned: p.activities.any((a) => a.day != null),
          ),
        );
      case _CampAction.delete:
        final sure = await confirm(
          context,
          title: 'Supprimer « ${p.camp.name} » ?',
          message:
              'Le camp est supprimé avec tout son planning et ses journées types, pour tous ses animateurs.',
          action: 'Supprimer',
        );
        if (!sure || !mounted) return;
        try {
          await context.readApp.deleteCamp(p.camp.id);
          if (mounted) context.pop();
        } catch (e) {
          if (mounted) showError(context, e);
        }
    }
  }

  Future<void> _openDayType(int id) async {
    await context.push('/camps/${widget.campId}/day-types/$id');
    if (mounted) await _load();
  }

  Future<void> _addDayType() async {
    int? made;
    final app = context.readApp;
    await showDialog<bool>(
      context: context,
      builder: (_) => NameDialog(
        title: 'Nouvelle journée type',
        maxLength: 60,
        save: (name) async =>
            made = await app.saveCampDayType(widget.campId, name),
      ),
    );
    if (made case final id? when mounted) await _openDayType(id);
  }

  List<Widget> _body(CampPlanning p) {
    final theme = Theme.of(context);
    final camp = p.camp;
    final days = camp.days;
    final day = days.contains(_day)
        ? _day!
        : days.contains(p.today)
        ? p.today
        : days.first;
    final count = p.activities.where((a) => a.day == day).length;
    return [
      Text(
        [campPeriod(camp), ?camp.place].join(' · '),
        style: theme.textTheme.titleMedium,
      ),
      Text(
        [
          for (final s in p.sections)
            if (camp.sectionIds.contains(s.id)) s.name,
        ].join(', '),
      ),
      const SizedBox(height: 24),
      Text('Planning', style: theme.textTheme.titleLarge),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final d in days)
            ChoiceChip(
              label: Text(campDayLabel(d)),
              selected: d == day,
              onSelected: (_) => setState(() => _day = d),
            ),
        ],
      ),
      const SizedBox(height: 16),
      Text(frDayDate(day), style: theme.textTheme.titleMedium),
      if (count == 0)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Text('Rien n’est encore prévu ce jour-là.'),
        ),
      CampTimetable(
        planning: p,
        day: day,
        onChanged: _load,
        actions: [
          if (p.activities.any((a) => a.dayTypeId != null))
            OutlinedButton.icon(
              icon: const AppIcon(AppIcons.copy),
              label: const Text('Appliquer une journée type'),
              onPressed: () =>
                  _open(ApplyDayTypeDialog(planning: p, days: [day])),
            ),
        ],
      ),
      const SizedBox(height: 32),
      Text('Journées types', style: theme.textTheme.titleLarge),
      const SizedBox(height: 4),
      Text(
        'Un horaire préparé une fois, puis appliqué aux jours du camp que tu choisis. Chaque jour se modifie ensuite sans changer la journée type.',
        style: theme.textTheme.bodySmall,
      ),
      for (final t in p.dayTypes)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const AppIcon(AppIcons.calendarDots),
          title: Text(t.name),
          subtitle: Text(
            activitiesText(
              p.activities.where((a) => a.dayTypeId == t.id).length,
            ),
          ),
          trailing: const Icon(LineIcons.caretRight),
          onTap: () => _openDayType(t.id),
        ),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          icon: const Icon(LineIcons.plus),
          label: const Text('Nouvelle journée type'),
          onPressed: _addDayType,
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final p = _planning;
    return Scaffold(
      appBar: PageBar(
        title: Text(p?.camp.name ?? 'Camp'),
        actions: [
          if (p != null)
            PopupMenuButton<_CampAction>(
              icon: const Icon(LineIcons.dotsThreeVertical),
              tooltip: 'Actions pour le camp',
              onSelected: (action) => _act(action, p),
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: _CampAction.edit,
                  child: Text('Modifier le camp'),
                ),
                PopupMenuItem(
                  value: _CampAction.delete,
                  child: Text('Supprimer le camp'),
                ),
              ],
            ),
        ],
      ),
      body: p == null
          ? _error == null
                ? const Center(child: CircularProgressIndicator())
                : PageBody(children: [Text(errorText(_error!))])
          : RefreshIndicator(
              onRefresh: _load,
              child: PageBody(children: _body(p)),
            ),
    );
  }
}
