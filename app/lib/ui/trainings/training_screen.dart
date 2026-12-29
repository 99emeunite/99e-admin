import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';
import 'training_dialogs.dart';
import 'training_path.dart';

/// The training of an animateur: each step of the path with its day, or still to do, the brevet
/// and the bûchettes it leads to, then the other trainings followed.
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

  TrainingPath? get _path {
    for (final p in _page?.people ?? const <TrainingPath>[]) {
      if (p.id == widget.personId) return p;
    }
    return null;
  }

  /// Notes a step, to start with the first one the path still lacks and has not planned, or
  /// changes [step].
  Future<void> _note(TrainingPath path, [TrainingStep? step]) async {
    final noted = {for (final s in path.steps) s.kind};
    final started = noted.any((kind) => kind.starts);
    final kinds = [
      for (final kind in TrainingKind.values)
        if (!(kind.starts ? started : kind.once && noted.contains(kind))) kind,
    ];
    final lacked = [
      for (final gap in path.missing)
        switch (gap) {
          TrainingGap.t1 => TrainingKind.t1,
          TrainingGap.t2 => TrainingKind.t2,
          TrainingGap.t3 => TrainingKind.t3,
          TrainingGap.tu => TrainingKind.tu,
          TrainingGap.camp || TrainingGap.secondCamp => TrainingKind.camp,
        },
    ];
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => TrainingStepDialog(
        today: _page!.today,
        people: [(id: path.id, name: path.name)],
        kinds: kinds,
        kind: lacked.where(kinds.contains).firstOrNull,
        step: step,
      ),
    );
    if (saved == true && mounted) await _load();
  }

  Widget _row(
    TrainingPath path, {
    required Widget leading,
    required String title,
    required String subtitle,
    TrainingStep? step,
  }) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: SizedBox(width: 56, child: Center(child: leading)),
    title: Text(title),
    subtitle: Text(subtitle),
    trailing: step != null && path.canWrite
        ? const AppIcon(AppIcons.pencilSimple, size: 20)
        : null,
    onTap: step != null && path.canWrite ? () => _note(path, step) : null,
  );

  Widget _stepRow(TrainingPath path, TrainingStep step, String title) {
    final today = _page!.today;
    return _row(
      path,
      leading: StepPill(step.kind, done: !step.day.isAfter(today)),
      title: title,
      subtitle: trainingDayText(step.day, today),
      step: step,
    );
  }

  Widget _toDo(
    TrainingPath path,
    TrainingKind kind,
    String title, [
    String? how,
  ]) => _row(
    path,
    leading: StepPill(kind, done: false),
    title: title,
    subtitle: how == null ? 'À faire' : 'À faire : $how',
  );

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

  List<Widget> _body(TrainingsPage page, TrainingPath path) {
    final theme = Theme.of(context);
    final today = page.today;
    List<TrainingStep> of(TrainingKind kind) => [
      for (final s in path.steps)
        if (s.kind == kind) s,
    ];
    TrainingStep? one(TrainingKind kind) => of(kind).firstOrNull;
    final start = path.steps.where((s) => s.kind.starts).firstOrNull;
    final sections = [
      for (final s in page.sections)
        if (s.leaderIds.contains(path.id)) s.name,
    ];
    final tus = of(TrainingKind.tu);
    final camps = of(TrainingKind.camp);
    final others = of(TrainingKind.other);
    final brevet = one(TrainingKind.brevet);
    final buchettes = one(TrainingKind.buchettes);
    return [
      Text(sections.join(', ')),
      const SizedBox(height: 8),
      PathPills(path, today: today),
      const SizedBox(height: 24),
      Text('Parcours', style: theme.textTheme.titleLarge),
      if (start != null)
        _stepRow(path, start, trainingKindLabel(start.kind))
      else
        _toDo(path, TrainingKind.t1, 'T1 ou pi-days'),
      if (one(TrainingKind.t2) case final step?)
        _stepRow(path, step, 'T2')
      else
        _toDo(path, TrainingKind.t2, 'T2'),
      for (final camp in camps)
        _stepRow(path, camp, 'Camp de ${camp.days} jours'),
      if (path.missing.contains(TrainingGap.camp) && camps.isEmpty)
        _toDo(
          path,
          TrainingKind.camp,
          'Camp',
          'un camp de 10 jours, ou deux de 6 à 9 jours',
        )
      else if (path.missing.contains(TrainingGap.secondCamp) &&
          camps.length < 2)
        _toDo(path, TrainingKind.camp, 'Second camp', '6 jours au moins'),
      if (one(TrainingKind.t3) case final step?)
        _stepRow(path, step, 'T3')
      else
        _toDo(path, TrainingKind.t3, 'T3'),
      for (final tu in tus) _stepRow(path, tu, 'TU (temps d’unité)'),
      for (var n = tus.length; n < 2; n++)
        _toDo(path, TrainingKind.tu, 'TU (temps d’unité)'),
      if (brevet != null)
        _row(
          path,
          leading: const AppIcon(AppIcons.certificate, size: 32),
          title: 'Brevet d’animateur',
          subtitle: brevet.day.isAfter(today)
              ? trainingDayText(brevet.day, today)
              : 'Reçu le ${frDate(brevet.day)}',
          step: brevet,
        )
      else if (start?.kind != TrainingKind.equivalence)
        _row(
          path,
          leading: const Opacity(
            opacity: .4,
            child: AppIcon(AppIcons.certificate, size: 32),
          ),
          title: 'Brevet d’animateur',
          subtitle: _brevet(path),
        ),
      if (buchettes != null)
        _row(
          path,
          leading: const AppIcon(AppIcons.woodBadge, size: 32),
          title: 'Bûchettes',
          subtitle: buchettes.day.isAfter(today)
              ? trainingDayText(buchettes.day, today)
              : 'Reçues le ${frDate(buchettes.day)}',
          step: buchettes,
        )
      else
        _row(
          path,
          leading: const Opacity(
            opacity: .4,
            child: AppIcon(AppIcons.woodBadge, size: 32),
          ),
          title: 'Bûchettes',
          subtitle: switch (path.completedOn) {
            final day? => 'À recevoir : parcours terminé le ${frDate(day)}',
            null => 'À la fin du parcours',
          },
        ),
      const SizedBox(height: 24),
      Text('Autres formations', style: theme.textTheme.titleLarge),
      if (others.isEmpty)
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text('Aucune autre formation notée.'),
        ),
      for (final other in others)
        _row(
          path,
          leading: const AppIcon(AppIcons.star, size: 28),
          title: other.title!,
          subtitle: trainingDayText(other.day, today),
          step: other,
        ),
      if (path.canWrite) ...[
        const SizedBox(height: 24),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            icon: const Icon(LineIcons.plus),
            label: const Text('Noter une étape'),
            onPressed: () => _note(path),
          ),
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    final path = _path;
    return Scaffold(
      appBar: PageBar(title: Text(path?.name ?? 'Parcours')),
      body: page == null
          ? _error == null
                ? const Center(child: CircularProgressIndicator())
                : PageBody(children: [Text(errorText(_error!))])
          : RefreshIndicator(
              onRefresh: _load,
              child: PageBody(
                children: path == null
                    ? const [
                        Text(
                          'Ce membre n’est pas animateur cette année : il n’a pas de parcours ici.',
                        ),
                      ]
                    : _body(page, path),
              ),
            ),
    );
  }
}
