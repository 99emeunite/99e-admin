import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../detail_row.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../map_button.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';
import 'camp_dialogs.dart';
import 'camp_journeys.dart';
import 'camp_meal.dart';
import 'camp_pass.dart';
import 'camp_timetable.dart';

enum _CampAction { edit, delete }

/// A camp: its days, each with what is planned at each hour, published to its participants or not,
/// its PASS, those participants, and its day types, timetables to copy onto the days chosen. Whoever
/// only takes part in it reads what is published.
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

  Future<void> _chooseParticipants(CampPlanning p) async {
    final List<SectionMember> members;
    try {
      members = await context.readApp.campMembers(p.camp.id);
    } catch (e) {
      if (mounted) showError(context, e);
      return;
    }
    if (mounted) {
      await _open(CampParticipantsDialog(planning: p, members: members));
    }
  }

  Future<void> _publish(List<CampActivity> activities, bool published) async {
    try {
      await context.readApp.publishCampActivities(widget.campId, [
        for (final a in activities)
          if (a.published != published) a.id,
      ], published: published);
    } catch (e) {
      if (mounted) showError(context, e);
    }
    if (mounted) await _load();
  }

  Future<void> _publishAll(List<CampActivity> planned, bool published) async {
    final sure = await confirm(
      context,
      title: published
          ? 'Publier tout le programme ?'
          : 'Ne plus rien publier ?',
      message: published
          ? 'Les participants verront le titre et les heures de toutes les activités prévues, pas leurs détails. Celles que tu ajouteras ensuite resteront à publier.'
          : 'Les participants ne verront plus aucune activité du camp.',
      action: published ? 'Tout publier' : 'Tout retirer',
    );
    if (sure && mounted) await _publish(planned, published);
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

  List<Widget> _participants(CampPlanning p) {
    final theme = Theme.of(context);
    // By person: an animateur of a section may be in another too.
    final leaders = {
      for (final m in p.participants)
        if (m.leader) m.id,
    };
    final all = {for (final m in p.participants) m.id};
    final led = all.length - leaders.length;
    return [
      const SizedBox(height: 32),
      Text('Participants', style: theme.textTheme.titleLarge),
      const SizedBox(height: 4),
      if (all.isEmpty)
        const Text('Personne n’est encore choisi.')
      else
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          shape: const Border(),
          childrenPadding: const EdgeInsets.only(bottom: 8),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          title: Text(participantsText(all.length)),
          subtitle: Text(
            [
              if (led > 0) '$led animé${led > 1 ? 's' : ''}',
              if (leaders.isNotEmpty)
                '${leaders.length} animateur${leaders.length > 1 ? 's' : ''}',
            ].join(' · '),
          ),
          children: [
            for (final section in {
              for (final m in p.participants) m.sectionName,
            })
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(section, style: theme.textTheme.titleSmall),
                    Text(
                      [
                        for (final m in p.participants)
                          if (m.sectionName == section) m.name,
                      ].join(', '),
                    ),
                  ],
                ),
              ),
          ],
        ),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          icon: const AppIcon(AppIcons.user),
          label: const Text('Choisir les participants'),
          onPressed: () => _chooseParticipants(p),
        ),
      ),
    ];
  }

  /// How much of the programme the participants see, and what changes it all at once.
  List<Widget> _publication(List<CampActivity> planned) {
    final published = planned.where((a) => a.published).length;
    return [
      Text(
        'Les participants ne voient que les activités publiées (l’œil ouvert) : leur titre et leurs heures, pas les détails.${planned.isEmpty ? '' : ' $published sur ${planned.length} publiée${published > 1 ? 's' : ''}.'}',
        style: Theme.of(context).textTheme.bodySmall,
      ),
      if (planned.isEmpty)
        const SizedBox(height: 8)
      else
        Wrap(
          spacing: 8,
          children: [
            if (published < planned.length)
              TextButton(
                onPressed: () => _publishAll(planned, true),
                child: const Text('Tout publier'),
              ),
            if (published > 0)
              TextButton(
                onPressed: () => _publishAll(planned, false),
                child: const Text('Tout retirer'),
              ),
          ],
        ),
    ];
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
    final planned = [
      for (final a in p.activities)
        if (a.day != null) a,
    ];
    final ofDay = [
      for (final a in planned)
        if (a.day == day) a,
    ];
    final dayPublished = ofDay.every((a) => a.published);
    return [
      Text(
        [campPeriod(camp), ?camp.place].join(' · '),
        style: theme.textTheme.titleMedium,
      ),
      Text('Organisé par ${campSections(camp, p.sections)}'),
      if (p.explorers.isNotEmpty)
        Text('En explo : ${p.explorers.map((e) => e.name).join(', ')}'),
      if (camp.address case final address?)
        DetailRow(AppIcons.tent, address, trailing: googleMapsButton(address)),
      const SizedBox(height: 24),
      Text(
        camp.organizes ? 'Planning' : 'Programme',
        style: theme.textTheme.titleLarge,
      ),
      const SizedBox(height: 8),
      if (camp.organizes)
        ..._publication(planned)
      else if (planned.isEmpty)
        const Text('Les organisateurs n’ont encore rien publié.'),
      if (camp.organizes || planned.isNotEmpty) ...[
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
        Row(
          children: [
            Expanded(
              child: Text(frDayDate(day), style: theme.textTheme.titleMedium),
            ),
            if (camp.organizes && ofDay.isNotEmpty)
              TextButton(
                onPressed: () => _publish(ofDay, !dayPublished),
                child: Text(
                  dayPublished ? 'Retirer la journée' : 'Publier la journée',
                ),
              ),
          ],
        ),
        if (ofDay.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              camp.organizes
                  ? 'Rien n’est encore prévu ce jour-là.'
                  : 'Rien n’est publié pour ce jour-là.',
            ),
          ),
        CampTimetable(
          planning: p,
          day: day,
          onPublish: (a, published) => _publish([a], published),
          onChanged: _load,
          actions: [
            OutlinedButton.icon(
              icon: const AppIcon(AppIcons.forkKnife),
              label: const Text('Ajouter un repas'),
              onPressed: () => _open(CampMealDialog(campId: camp.id, day: day)),
            ),
            if (p.activities.any((a) => a.dayTypeId != null))
              OutlinedButton.icon(
                icon: const AppIcon(AppIcons.copy),
                label: const Text('Appliquer une journée type'),
                onPressed: () =>
                    _open(ApplyDayTypeDialog(planning: p, days: [day])),
              ),
          ],
        ),
      ],
      CampJourneys(
        planning: p,
        onEdit: (way) => _open(CampJourneyDialog(planning: p, way: way)),
      ),
      if (camp.organizes) ...[
        CampPass(
          planning: p,
          onEdit: () => _open(CampIntentionsDialog(planning: p)),
        ),
        ..._participants(p),
        ..._dayTypes(p),
      ],
    ];
  }

  List<Widget> _dayTypes(CampPlanning p) {
    final theme = Theme.of(context);
    return [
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
          if (p != null && p.camp.organizes)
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
