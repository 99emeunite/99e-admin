import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../icons.dart';

/// The colours of the steps in the drawing Les Scouts make of the path, which the crest takes too.
const _t1 = Color(0xFFF5A623);
const _t2 = Color(0xFFEF7D1A);
const _t3 = Color(0xFFD94A8C);
const _tu = Color(0xFF2BB5D0);
const _camp = Color(0xFF2A7355);

Color trainingColor(TrainingKind kind) => switch (kind) {
  TrainingKind.t2 => _t2,
  TrainingKind.t3 => _t3,
  TrainingKind.tu => _tu,
  TrainingKind.camp => _camp,
  _ => _t1,
};

/// « T1 », « TU », « Camp »: a step of the path as it is told in a pill, a path's start as a T1
/// unless it is pi-days.
String trainingPillLabel(TrainingKind kind) => switch (kind) {
  TrainingKind.t2 => 'T2',
  TrainingKind.t3 => 'T3',
  TrainingKind.tu => 'TU',
  TrainingKind.camp => 'Camp',
  TrainingKind.piDays => 'Pi-days',
  _ => 'T1',
};

/// The six parts of a path, in the order of the federation's drawing, and whether each is done: a
/// camp once the practice is whole.
List<({TrainingKind kind, bool done})> pathParts(TrainingPath path) {
  final missing = path.missing;
  final tus = missing.where((g) => g == TrainingGap.tu).length;
  return [
    (kind: TrainingKind.t1, done: !missing.contains(TrainingGap.t1)),
    (kind: TrainingKind.t2, done: !missing.contains(TrainingGap.t2)),
    (
      kind: TrainingKind.camp,
      done:
          !missing.contains(TrainingGap.camp) &&
          !missing.contains(TrainingGap.secondCamp),
    ),
    (kind: TrainingKind.t3, done: !missing.contains(TrainingGap.t3)),
    (kind: TrainingKind.tu, done: tus < 2),
    (kind: TrainingKind.tu, done: tus == 0),
  ];
}

/// A step of the path: in its colour once [done], an outline until then.
class StepPill extends StatelessWidget {
  const StepPill(this.kind, {super.key, required this.done});

  final TrainingKind kind;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = trainingColor(kind);
    final label = trainingPillLabel(kind);
    final onColor =
        ThemeData.estimateBrightnessForColor(color) == Brightness.dark
        ? Colors.white
        : const Color(0xFF011831);
    return Semantics(
      label: done ? '$label : fait' : '$label : à faire',
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minWidth: 34),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: done ? color : null,
          border: Border.all(
            color: done ? color : theme.colorScheme.outlineVariant,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: theme.textTheme.labelMedium?.copyWith(
            color: done ? onColor : theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

/// A path at a glance: its six parts as pills, then the brevet and the bûchettes once received.
class PathPills extends StatelessWidget {
  const PathPills(this.path, {super.key, required this.today});

  final TrainingPath path;
  final DateTime today;

  bool _received(TrainingKind kind) =>
      path.steps.any((s) => s.kind == kind && !s.day.isAfter(today));

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 4,
    runSpacing: 4,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      for (final part in pathParts(path)) StepPill(part.kind, done: part.done),
      if (_received(TrainingKind.brevet))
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
