import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../detail_row.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';
import 'training_dialogs.dart';
import 'training_path.dart';

/// The training of a member: each step of their path with its day, or still to do, and what it
/// leads to, the brevet for an animateur's and the bûchettes; both paths for whoever has two; then
/// the other trainings followed.
class TrainingScreen extends StatefulWidget {
  const TrainingScreen({super.key, required this.personId});

  final int personId;

  @override
  State<TrainingScreen> createState() => _TrainingScreenState();
}

class _TrainingScreenState extends State<TrainingScreen> with ReloadsWhenBack {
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

  Training? get _training {
    for (final t in _page?.people ?? const <Training>[]) {
      if (t.id == widget.personId) return t;
    }
    return null;
  }

  /// Notes a step of one of the member's paths, to start with the first one they still lack and
  /// have not planned, or changes [step]. With [formerLeader], a step of the animateurs' path, for
  /// a member of the unit staff who followed it before: it then becomes one of their paths.
  Future<void> _note(
    Training training, {
    TrainingStep? step,
    bool formerLeader = false,
  }) async {
    final noted = {for (final s in training.steps) s.kind};
    final started = noted.any((kind) => kind.starts);
    final tracks = {for (final path in training.paths) path.track};
    final kinds = [
      for (final kind in TrainingKind.values)
        if ((formerLeader
                ? kind.track == TrainingTrack.leader
                : kind.track == null || tracks.contains(kind.track)) &&
            !(kind.starts ? started : kind.once && noted.contains(kind)))
          kind,
    ];
    final lacked = [
      for (final path in training.paths)
        for (final gap in path.missing)
          switch (gap) {
            TrainingGap.t1 => TrainingKind.t1,
            TrainingGap.t2 => TrainingKind.t2,
            TrainingGap.t3 => TrainingKind.t3,
            TrainingGap.tu => TrainingKind.tu,
            TrainingGap.camp || TrainingGap.secondCamp => TrainingKind.camp,
            TrainingGap.bonToGo => TrainingKind.bonToGo,
            TrainingGap.janu || TrainingGap.more => TrainingKind.janu,
            TrainingGap.relais || TrainingGap.moreRelais => TrainingKind.relais,
          },
    ];
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => TrainingStepDialog(
        today: _page!.today,
        people: [
          (
            id: training.id,
            name: training.name,
            totem: bothTotems(training.totem, training.cubTotem),
          ),
        ],
        kinds: kinds,
        kind: lacked.where(kinds.contains).firstOrNull,
        step: step,
      ),
    );
    if (saved == true && mounted) await _load();
  }

  Widget _row(
    Training training, {
    required Widget leading,
    required String title,
    required String subtitle,
    TrainingStep? step,
  }) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: SizedBox(width: 88, child: Center(child: leading)),
    title: Text(title),
    subtitle: Text(subtitle),
    trailing: step != null && training.canWrite
        ? const AppIcon(AppIcons.pencilSimple, size: 20)
        : null,
    onTap: step != null && training.canWrite
        ? () => _note(training, step: step)
        : null,
  );

  Widget _stepRow(Training training, TrainingStep step, String title) {
    final today = _page!.today;
    return _row(
      training,
      leading: StepPill(pillOf(step.kind), done: !step.day.isAfter(today)),
      title: title,
      subtitle: trainingDayText(step.day, today),
      step: step,
    );
  }

  Widget _toDo(Training training, PillStep pill, String title, [String? how]) =>
      _row(
        training,
        leading: StepPill(pill, done: false),
        title: title,
        subtitle: how == null ? 'À faire' : 'À faire : $how',
      );

  /// The step of [kind] noted once, or that it is still to do.
  Widget _once(Training training, TrainingKind kind) {
    final step = training.steps.where((s) => s.kind == kind).firstOrNull;
    final title = trainingKindLabel(kind);
    return step == null
        ? _toDo(training, pillOf(kind), title)
        : _stepRow(training, step, title);
  }

  String _brevet(TrainingPath path) {
    final today = _page!.today;
    final by = path.brevetBy;
    final completedOn = path.completedOn;
    if (by == null) {
      return 'À la fin du parcours, s’il est terminé dans les 3 ans';
    }
    if (completedOn == null) {
      return today.isAfter(by)
          ? 'Le délai de 3 ans est dépassé depuis le ${frDate(by)} : une dérogation se demande à la fédération'
          : 'Parcours à terminer pour le ${frDate(by)}';
    }
    return completedOn.isAfter(by)
        ? 'Parcours terminé après le délai de 3 ans (${frDate(by)}) : une dérogation se demande à la fédération'
        : 'À recevoir : parcours terminé le ${frDate(completedOn)}';
  }

  /// What a path led to, received on the day of its [step] or still to receive: [toReceive] says
  /// when.
  Widget _outcome(
    Training training, {
    required AppIcons icon,
    required String title,
    required String received,
    required TrainingStep? step,
    required String toReceive,
  }) {
    final today = _page!.today;
    return _row(
      training,
      leading: Opacity(
        opacity: step == null ? .4 : 1,
        child: AppIcon(icon, size: 32),
      ),
      title: title,
      subtitle: switch (step) {
        null => toReceive,
        final step when step.day.isAfter(today) => trainingDayText(
          step.day,
          today,
        ),
        final step => '$received ${frDate(step.day)}',
      },
      step: step,
    );
  }

  List<Widget> _leaderRows(Training training, TrainingPath path) {
    List<TrainingStep> of(TrainingKind kind) => [
      for (final s in training.steps)
        if (s.kind == kind) s,
    ];
    final start = training.steps.where((s) => s.kind.starts).firstOrNull;
    final tus = of(TrainingKind.tu);
    final camps = of(TrainingKind.camp);
    final brevet = of(TrainingKind.brevet).firstOrNull;
    return [
      if (start != null)
        _stepRow(training, start, trainingKindLabel(start.kind))
      else
        _toDo(training, pillOf(TrainingKind.t1), 'T1 ou pi-days'),
      _once(training, TrainingKind.t2),
      for (final camp in camps)
        _stepRow(training, camp, 'Camp de ${camp.days} jours'),
      if (path.missing.contains(TrainingGap.camp) && camps.isEmpty)
        _toDo(
          training,
          pillOf(TrainingKind.camp),
          'Camp',
          'un camp de 10 jours, ou deux de 6 à 9 jours',
        )
      else if (path.missing.contains(TrainingGap.secondCamp) &&
          camps.length < 2)
        _toDo(
          training,
          pillOf(TrainingKind.camp),
          'Second camp',
          '6 jours au moins',
        ),
      _once(training, TrainingKind.t3),
      for (final tu in tus) _stepRow(training, tu, 'TU (temps d’unité)'),
      for (var n = tus.length; n < 2; n++)
        _toDo(training, pillOf(TrainingKind.tu), 'TU (temps d’unité)'),
      if (brevet != null || start?.kind != TrainingKind.equivalence)
        _outcome(
          training,
          icon: AppIcons.certificate,
          title: 'Brevet d’animateur',
          received: 'Reçu le',
          step: brevet,
          toReceive: _brevet(path),
        ),
    ];
  }

  List<Widget> _unitRows(Training training, TrainingPath path) {
    List<TrainingStep> of(TrainingKind kind) => [
      for (final s in training.steps)
        if (s.kind == kind) s,
    ];
    final janus = of(TrainingKind.janu);
    final relais = of(TrainingKind.relais);
    return [
      _once(training, TrainingKind.bonToGo),
      for (final janu in janus) _stepRow(training, janu, 'JANU'),
      if (janus.isEmpty) _toDo(training, pillOf(TrainingKind.janu), 'JANU'),
      for (final relai in relais) _stepRow(training, relai, 'Relais'),
      if (relais.length < 4)
        _toDo(
          training,
          pillOf(TrainingKind.relais),
          'Relais',
          'encore ${4 - relais.length} sur 4',
        ),
      if (path.missing.contains(TrainingGap.more))
        _toDo(training, morePill, 'En plus', 'une JANU ou deux relais')
      else if (path.missing.contains(TrainingGap.moreRelais))
        _toDo(training, morePill, 'En plus', 'une JANU ou un relais'),
    ];
  }

  List<Widget> _body(TrainingsPage page, Training training) {
    final theme = Theme.of(context);
    final today = page.today;
    final sections = [
      for (final s in page.sections)
        if (s.leaderIds.contains(training.id)) s.name,
    ];
    final others = [
      for (final s in training.steps)
        if (s.kind == TrainingKind.other) s,
    ];
    final buchettes = training.steps
        .where((s) => s.kind == TrainingKind.buchettes)
        .firstOrNull;
    return [
      Text(sections.join(', ')),
      if (training.totem case final totem?)
        DetailRow(AppIcons.pawPrint, 'Totem : $totem'),
      if (training.cubTotem case final cubTotem?)
        DetailRow(AppIcons.tree, 'Totem louveteau : $cubTotem'),
      for (final path in training.paths) ...[
        const SizedBox(height: 24),
        Text(
          training.paths.length == 1
              ? 'Parcours'
              : switch (path.track) {
                  TrainingTrack.leader => 'Parcours d’animateur',
                  TrainingTrack.unit => 'Parcours du staff d’unité',
                },
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        PathPills(path, steps: training.steps, today: today),
        ...switch (path.track) {
          TrainingTrack.leader => _leaderRows(training, path),
          TrainingTrack.unit => _unitRows(training, path),
        },
        _outcome(
          training,
          icon: AppIcons.woodBadge,
          title: 'Bûchettes',
          received: 'Reçues le',
          step: buchettes,
          toReceive: switch (path.completedOn) {
            final day? => 'À recevoir : parcours terminé le ${frDate(day)}',
            null => 'À la fin du parcours',
          },
        ),
      ],
      const SizedBox(height: 24),
      Text('Autres formations', style: theme.textTheme.titleLarge),
      if (others.isEmpty)
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text('Aucune autre formation notée.'),
        ),
      for (final other in others)
        _row(
          training,
          leading: const AppIcon(AppIcons.star, size: 28),
          title: other.title!,
          subtitle: trainingDayText(other.day, today),
          step: other,
        ),
      if (training.canWrite) ...[
        const SizedBox(height: 24),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            icon: const Icon(LineIcons.plus),
            label: const Text('Noter une étape'),
            onPressed: () => _note(training),
          ),
        ),
        if (training.paths.every((path) => path.track == TrainingTrack.unit))
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(LineIcons.plus),
              label: const Text('Noter une étape du parcours d’animateur'),
              onPressed: () => _note(training, formerLeader: true),
            ),
          ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    final training = _training;
    return Scaffold(
      appBar: PageBar(title: Text(training?.name ?? 'Parcours')),
      body: page == null
          ? _error == null
                ? const Center(child: CircularProgressIndicator())
                : PageBody(children: [Text(errorText(_error!))])
          : RefreshIndicator(
              onRefresh: _load,
              child: PageBody(
                children: training == null
                    ? const [
                        Text(
                          'Ce membre n’est pas animateur cette année : il n’a pas de parcours ici.',
                        ),
                      ]
                    : _body(page, training),
              ),
            ),
    );
  }
}
