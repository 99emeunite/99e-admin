import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';
import 'training_dialogs.dart';
import 'training_path.dart';

/// The training of the animateurs, section by section: the path of each at a glance, which opens
/// on its steps, the member's own first, and the pi-days of the pionniers.
class TrainingsScreen extends StatefulWidget {
  const TrainingsScreen({super.key});

  @override
  State<TrainingsScreen> createState() => _TrainingsScreenState();
}

class _TrainingsScreenState extends State<TrainingsScreen>
    with ReloadsWhenBack {
  TrainingsPage? _page;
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
    List<({int id, String name})> people, [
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

  /// A member's training at a glance: their path of [track], or each of their paths.
  Widget _card(TrainingsPage page, Training training, [TrainingTrack? track]) {
    final theme = Theme.of(context);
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
                    Text(training.name, style: theme.textTheme.titleMedium),
                    for (final path in training.paths)
                      if (track == null || path.track == track)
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

  List<Widget> _piDays(TrainingsPage page, SectionPiDays piDays) {
    final theme = Theme.of(context);
    if (!piDays.notes && piDays.noted.isEmpty) return const [];
    return [
      const SizedBox(height: 16),
      Text('Pi-days des pionniers', style: theme.textTheme.titleMedium),
      Text(
        'Pour un pionnier de dernière année, le pi-days remplace le T1.',
        style: theme.textTheme.bodySmall,
      ),
      for (final noted in piDays.noted)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: StepPill(pillOf(TrainingKind.piDays), done: true),
          title: Text(noted.name),
          subtitle: Text(trainingDayText(noted.day, page.today)),
          onTap: piDays.notes
              ? () => _notePiDays(page, [
                  (id: noted.personId, name: noted.name),
                ], noted)
              : null,
        ),
      if (piDays.notes && piDays.pionniers.isNotEmpty)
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
    return RefreshIndicator(
      onRefresh: _load,
      child: PageBody(
        children: [
          if (trainings[page.me] case final mine?) ...[
            Text('Mon parcours', style: theme.textTheme.titleLarge),
            _card(page, mine),
            const SizedBox(height: 24),
          ],
          for (final s in page.sections)
            if (s.leaderIds.isNotEmpty || s.piDays != null) ...[
              Text(s.name, style: theme.textTheme.titleLarge),
              for (final id in s.leaderIds)
                _card(page, trainings[id]!, s.track),
              ...?switch (s.piDays) {
                final piDays? => _piDays(page, piDays),
                null => null,
              },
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
