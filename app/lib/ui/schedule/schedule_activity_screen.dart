import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../camps/camp_dialogs.dart';
import '../camps/camp_timetable.dart';
import '../explos/host_pill.dart';
import '../icons.dart';
import '../members/section_screen.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';
import 'schedule_texts.dart';

/// An activity of the schedule, a meeting above all: the pionniers who explore its sections there,
/// those who come to the member's sections first; then, for a section the member plans for, the
/// animateurs in charge and what is planned at each hour, tied to the PASS as in a camp. Who plans
/// for several sections reads one at a time, their own first.
class ScheduleActivityScreen extends StatefulWidget {
  const ScheduleActivityScreen({super.key, required this.activityId});

  final int activityId;

  @override
  State<ScheduleActivityScreen> createState() => _ScheduleActivityScreenState();
}

class _ScheduleActivityScreenState extends State<ScheduleActivityScreen>
    with ReloadsWhenBack {
  ScheduleActivityPage? _page;
  Object? _error;

  /// The section whose plan is shown, the first until the member chooses another.
  int? _sectionId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void reload() => _load();

  Future<void> _load() async {
    try {
      final page = await context.readApp.scheduleActivity(widget.activityId);
      if (!mounted) return;
      setState(() {
        _page = page;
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

  /// The camp that holds what the section plans, made if it had none.
  Future<int> _campId(SectionPlan plan) async =>
      plan.camp?.camp.id ??
      await context.readApp.scheduledCamp(widget.activityId, plan.sectionId);

  /// Plans the first activity of a section that had planned nothing yet.
  Future<void> _start(SectionPlan plan) async {
    try {
      await _campId(plan);
    } catch (e) {
      if (mounted) showError(context, e);
      return;
    }
    await _load();
    final made = _page?.plans
        .where((p) => p.sectionId == plan.sectionId)
        .firstOrNull
        ?.camp;
    if (!mounted || made == null) return;
    await _open(
      CampActivityDialog(
        camp: made.camp,
        leaders: made.leaders,
        day: made.camp.fromDay,
      ),
    );
  }

  List<Widget> _explos(ScheduleActivityPage p, List<CampSection> sections) {
    final theme = Theme.of(context);
    return [
      const SizedBox(height: 24),
      Text('Explos', style: theme.textTheme.titleLarge),
      const SizedBox(height: 8),
      if (p.explorers.isEmpty)
        const Text('Aucun pionnier ne vient en explo.')
      else
        for (final section in sections)
          if ([
                for (final e in p.explorers)
                  if (e.sectionId == section.id) e,
              ]
              case final explorers when explorers.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  SectionPill(section),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final e in explorers)
                          NameWithTotem(e.name, e.totem),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    ];
  }

  List<Widget> _plan(SectionPlan plan, CampSection section) {
    final theme = Theme.of(context);
    final camp = plan.camp;
    final inCharge = camp?.inCharge ?? const <CampLeader>[];
    final days = camp?.camp.days ?? const <DateTime>[];
    return [
      Text(section.name, style: theme.textTheme.titleLarge),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const AppIcon(AppIcons.circlesThree),
        title: const Text('Animateurs en charge'),
        subtitle: Text(
          inCharge.isEmpty
              ? 'Pas encore choisis'
              : inCharge.map((l) => l.name).join(', '),
        ),
        trailing: IconButton(
          tooltip: 'Choisir les animateurs en charge : ${section.name}',
          icon: const AppIcon(AppIcons.pencilSimple),
          onPressed: () => _open(
            CampLeadersDialog(
              campId: () => _campId(plan),
              leaders: camp?.leaders ?? plan.leaders,
              inCharge: inCharge,
            ),
          ),
        ),
      ),
      Text('Activités', style: theme.textTheme.titleMedium),
      if (camp == null || !camp.activities.any((a) => a.day != null))
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Text('Rien n’est encore prévu.'),
        ),
      if (camp == null)
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            icon: const Icon(LineIcons.plus),
            label: const Text('Ajouter une activité'),
            onPressed: () => _start(plan),
          ),
        )
      else
        for (final day in days) ...[
          if (days.length > 1)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(frDayDate(day), style: theme.textTheme.titleSmall),
            ),
          CampTimetable(planning: camp, day: day, onChanged: _load),
        ],
    ];
  }

  List<Widget> _body(ScheduleActivityPage p) {
    final theme = Theme.of(context);
    final a = p.activity;
    final sections = [
      ...p.sections.where((s) => s.led),
      ...p.sections.where((s) => !s.led),
    ];
    final plans = [
      for (final section in sections)
        for (final plan in p.plans)
          if (plan.sectionId == section.id) (plan, section),
    ];
    final shown =
        plans.where((plan) => plan.$2.id == _sectionId).firstOrNull ??
        plans.firstOrNull;
    return [
      Text(
        scheduleWhen(a.fromDay, a.toDay, a.startsAt, a.endsAt),
        style: theme.textTheme.titleMedium,
      ),
      Text('Pour ${listed([for (final s in p.sections) s.name])}'),
      if (a.draft)
        Text(
          'Brouillon : seuls le staff d’unité et les administrateurs le voient.',
          style: theme.textTheme.bodySmall,
        ),
      if (a.kind == ActivityKind.meeting || p.explorers.isNotEmpty)
        ..._explos(p, sections),
      if (shown case (final plan, final section)) ...[
        const SizedBox(height: 32),
        if (plans.length > 1) ...[
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final (_, other) in plans)
                ChoiceChip(
                  label: Text(other.name),
                  selected: other.id == section.id,
                  onSelected: (_) => setState(() => _sectionId = other.id),
                ),
            ],
          ),
          const SizedBox(height: 16),
        ],
        ..._plan(plan, section),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final p = _page;
    return Scaffold(
      appBar: PageBar(title: Text(p?.activity.title ?? 'Activité')),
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
