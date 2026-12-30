import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/search.dart';
import '../icons.dart';
import '../members/section_screen.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../search_field.dart';
import '../shell.dart';
import 'training_dialogs.dart';
import 'training_path.dart';

/// The training of the animateurs, section by section: the path of each at a glance, which opens
/// on its steps, the member's own first, and the pi-days of the pionniers. A search by name or totem
/// keeps those it finds, and the T1, the T2 and the T3 those who followed each one chosen.
class TrainingsScreen extends StatefulWidget {
  const TrainingsScreen({super.key});

  @override
  State<TrainingsScreen> createState() => _TrainingsScreenState();
}

class _TrainingsScreenState extends State<TrainingsScreen>
    with ReloadsWhenBack {
  TrainingsPage? _page;
  Object? _error;
  final _search = TextEditingController();
  final _followed = <TrainingKind>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  void reload() => _load();

  Future<void> _load() async {
    try {
      final page = await context.readApp.trainings();
      if (!mounted) return;
      setState(() {
        _page = page;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _open(int personId) async {
    await context.push('/trainings/people/$personId');
    if (mounted) await _load();
  }

  Future<void> _notePiDays(
    TrainingsPage page,
    List<({int id, String name, String? totem})> people, [
    PiDays? noted,
  ]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => TrainingStepDialog(
        today: page.today,
        people: people,
        kinds: const [TrainingKind.piDays],
        step: noted == null
            ? null
            : TrainingStep(
                id: noted.id,
                kind: TrainingKind.piDays,
                day: noted.day,
                days: null,
                title: null,
              ),
      ),
    );
    if (saved == true && mounted) await _load();
  }

  bool get _narrowed => _search.text.trim().isNotEmpty || _followed.isNotEmpty;

  bool _found(String name, String? totems) =>
      matches([name, ?totems].join(' '), _search.text);

  bool _shows(Training training) =>
      _found(training.name, bothTotems(training.totem, training.cubTotem)) &&
      _followed.every((kind) => hasFollowed(training, kind));

  /// A member's training at a glance: in [section], the path followed there and whether they lead
  /// it, else each of their paths.
  Widget _card(
    TrainingsPage page,
    Training training, [
    TrainingSection? section,
  ]) {
    final theme = Theme.of(context);
    // The unit staff's T1, T2 and T3 are in the path they followed before.
    bool shown(TrainingPath path) =>
        section == null ||
        path.track == section.track ||
        (_followed.isNotEmpty && path.track == TrainingTrack.leader);
    return Card.outlined(
      margin: const EdgeInsets.only(top: 8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _open(training.id),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DefaultTextStyle.merge(
                      style: theme.textTheme.titleMedium,
                      child: NameWithTotem(
                        training.name,
                        bothTotems(training.totem, training.cubTotem),
                      ),
                    ),
                    if (section != null &&
                        section.inChargeIds.contains(training.id))
                      Text(switch (section.track) {
                        TrainingTrack.leader => animateurResponsable,
                        TrainingTrack.unit => 'Animateur d’unité',
                      }, style: theme.textTheme.bodySmall),
                    for (final path in training.paths)
                      if (shown(path))
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: PathPills(
                            path,
                            steps: training.steps,
                            today: page.today,
                          ),
                        ),
                  ],
                ),
              ),
              const Icon(LineIcons.caretRight),
            ],
          ),
        ),
      ),
    );
  }

  /// Those a search finds; none once a training is chosen, which is for the animateurs.
  List<Widget> _piDays(TrainingsPage page, SectionPiDays piDays) {
    final theme = Theme.of(context);
    final noted = [
      if (_followed.isEmpty)
        for (final p in piDays.noted)
          if (_found(p.name, p.totem)) p,
    ];
    final notes = piDays.notes && !_narrowed;
    if (!notes && noted.isEmpty) return const [];
    return [
      const SizedBox(height: 16),
      Text('Pi-days des pionniers', style: theme.textTheme.titleMedium),
      Text(
        'Pour un pionnier de dernière année, le pi-days remplace le T1.',
        style: theme.textTheme.bodySmall,
      ),
      for (final p in noted)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: StepPill(pillOf(TrainingKind.piDays), done: true),
          title: NameWithTotem(p.name, p.totem),
          subtitle: Text(trainingDayText(p.day, page.today)),
          onTap: piDays.notes
              ? () => _notePiDays(page, [
                  (id: p.personId, name: p.name, totem: p.totem),
                ], p)
              : null,
        ),
      if (notes && piDays.pionniers.isNotEmpty)
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            icon: const Icon(LineIcons.plus),
            label: const Text('Noter un pi-days'),
            onPressed: () => _notePiDays(page, piDays.pionniers),
          ),
        ),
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
                ? 'Les formations sont ouvertes aux animateurs, à la Route et au staff d’unité.'
                : 'Ton compte n’est relié à aucun membre de l’unité, le module Formations ne sait donc pas encore qui tu es. Un administrateur le relie à ta fiche dans le mode admin, onglet « Utilisateurs ».',
          ),
        ],
      );
    }
    final theme = Theme.of(context);
    final trainings = {for (final p in page.people) p.id: p};
    final sections = [
      for (final s in page.sections)
        (
          name: s.name,
          rows: [
            for (final id in s.leaderIds)
              if (_shows(trainings[id]!)) _card(page, trainings[id]!, s),
            if (s.piDays case final piDays?) ..._piDays(page, piDays),
          ],
        ),
    ].where((s) => s.rows.isNotEmpty);
    return RefreshIndicator(
      onRefresh: _load,
      child: PageBody(
        children: [
          SearchField(
            _search,
            label: 'Rechercher par nom ou par totem',
            onChanged: () => setState(() {}),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('A suivi :'),
              for (final kind in const [
                TrainingKind.t1,
                TrainingKind.t2,
                TrainingKind.t3,
              ])
                FilterChip(
                  label: Text(trainingKindLabel(kind)),
                  selected: _followed.contains(kind),
                  onSelected: (chosen) => setState(
                    () => chosen ? _followed.add(kind) : _followed.remove(kind),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (trainings[page.me] case final mine? when !_narrowed) ...[
            Text('Mon parcours', style: theme.textTheme.titleLarge),
            _card(page, mine),
            const SizedBox(height: 24),
          ],
          if (_narrowed && sections.isEmpty) ...[
            const Text('Personne ne correspond.'),
            const SizedBox(height: 24),
          ],
          for (final (:name, :rows) in sections) ...[
            Text(name, style: theme.textTheme.titleLarge),
            ...rows,
            const SizedBox(height: 24),
          ],
          Text(
            'Animateurs : T1 (ou pi-days), T2, T3, deux TU et un camp de 10 jours, ou deux de 6 à 9 jours. Terminé dans les 3 ans, le parcours donne le brevet d’animateur ; dans tous les cas, les bûchettes.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 4),
          Text(
            'Staff d’unité : une journée Bon to go, une JANU, quatre relais et, en plus, une JANU ou deux relais, puis les bûchettes.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
