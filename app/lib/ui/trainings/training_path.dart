import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../icons.dart';

/// The colours of the steps in the drawings Les Scouts make of the two paths; the crest takes
/// those of the T1, the T2 and the T3.
const _t1 = Color(0xFFF5A623);
const _t2 = Color(0xFFEF7D1A);
const _t3 = Color(0xFFD94A8C);
const _tu = Color(0xFF2BB5D0);
const _camp = Color(0xFF2A7355);
const _bonToGo = Color(0xFF1EA7C5);
const _janu = Color(0xFF95C11F);
const _relais = Color(0xFFEF7D00);
const _more = Color(0xFF7A3B69);

/// What a pill tells: [label], in [color] once the step is done.
typedef PillStep = ({String label, Color color});

const morePill = (label: 'En plus', color: _more);

/// A step as a pill tells it: a path's start as a T1 unless it is pi-days.
PillStep pillOf(TrainingKind kind) => switch (kind) {
  TrainingKind.t2 => (label: 'T2', color: _t2),
  TrainingKind.t3 => (label: 'T3', color: _t3),
  TrainingKind.tu => (label: 'TU', color: _tu),
  TrainingKind.camp => (label: 'Camp', color: _camp),
  TrainingKind.piDays => (label: 'Pi-days', color: _t1),
  TrainingKind.bonToGo => (label: 'Bon to go', color: _bonToGo),
  TrainingKind.janu => (label: 'JANU', color: _janu),
  TrainingKind.relais => (label: 'Relais', color: _relais),
  _ => (label: 'T1', color: _t1),
};

/// The parts of a path, in the order of the federation's drawing of it, and whether each is done:
/// a camp once the practice is whole.
List<({PillStep step, bool done})> pathParts(TrainingPath path) {
  final missing = path.missing;
  int lacks(TrainingGap gap) => missing.where((g) => g == gap).length;
  bool has(TrainingGap gap) => !missing.contains(gap);
  ({PillStep step, bool done}) part(TrainingKind kind, bool done) =>
      (step: pillOf(kind), done: done);
  return switch (path.track) {
    TrainingTrack.leader => [
      part(TrainingKind.t1, has(TrainingGap.t1)),
      part(TrainingKind.t2, has(TrainingGap.t2)),
      part(
        TrainingKind.camp,
        has(TrainingGap.camp) && has(TrainingGap.secondCamp),
      ),
      part(TrainingKind.t3, has(TrainingGap.t3)),
      for (var n = 2; n > 0; n--)
        part(TrainingKind.tu, lacks(TrainingGap.tu) < n),
    ],
    TrainingTrack.unit => [
      part(TrainingKind.bonToGo, has(TrainingGap.bonToGo)),
      part(TrainingKind.janu, has(TrainingGap.janu)),
      for (var n = 4; n > 0; n--)
        part(TrainingKind.relais, lacks(TrainingGap.relais) < n),
      (
        step: morePill,
        done: has(TrainingGap.more) && has(TrainingGap.moreRelais),
      ),
    ],
  };
}

/// Whether [training] has the pill of [kind] full: for the T1, the pi-days or the equivalence that
/// stands for it too.
bool hasFollowed(Training training, TrainingKind kind) => training.paths.any(
  (path) =>
      pathParts(path).any((part) => part.done && part.step == pillOf(kind)),
);

/// A step of a path: in its colour once [done], an outline until then.
class StepPill extends StatelessWidget {
  const StepPill(this.step, {super.key, required this.done});

  final PillStep step;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onColor =
        ThemeData.estimateBrightnessForColor(step.color) == Brightness.dark
        ? Colors.white
        : const Color(0xFF011831);
    return Semantics(
      label: done ? '${step.label} : fait' : '${step.label} : à faire',
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minWidth: 34),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: done ? step.color : null,
          border: Border.all(
            color: done ? step.color : theme.colorScheme.outlineVariant,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          step.label,
          textAlign: TextAlign.center,
          softWrap: false,
          style: theme.textTheme.labelMedium?.copyWith(
            color: done ? onColor : theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

/// A path at a glance: its parts as pills, then what it led to once received: the brevet, for an
/// animateur's, and the bûchettes.
class PathPills extends StatelessWidget {
  const PathPills(
    this.path, {
    super.key,
    required this.steps,
    required this.today,
  });

  final TrainingPath path;

  /// Those of the member whose path it is.
  final List<TrainingStep> steps;
  final DateTime today;

  bool _received(TrainingKind kind) =>
      steps.any((s) => s.kind == kind && !s.day.isAfter(today));

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 4,
    runSpacing: 4,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      for (final part in pathParts(path)) StepPill(part.step, done: part.done),
      if (path.track == TrainingTrack.leader && _received(TrainingKind.brevet))
        const AppIcon(
          AppIcons.certificate,
          size: 22,
          semanticLabel: 'Brevet reçu',
        ),
      if (_received(TrainingKind.buchettes))
        const AppIcon(
          AppIcons.woodBadge,
          size: 22,
          semanticLabel: 'Bûchettes reçues',
        ),
    ],
  );
}
