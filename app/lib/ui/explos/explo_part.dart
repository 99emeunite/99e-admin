import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../messages.dart';
import '../scope.dart';
import 'explo_dialogs.dart';

String _stateLabel(ExploState state) => switch (state) {
  ExploState.planned => 'prévue',
  ExploState.done => 'faite',
  ExploState.undated => 'à replanifier',
};

/// An explo under [title], the pionnier's name or the section's: its activities, what the section
/// wrote of it, and what the member may do with it, after which [onChanged] is called.
class ExploPart extends StatelessWidget {
  const ExploPart(
    this.explo, {
    super.key,
    required this.pionnier,
    required this.host,
    required this.title,
    required this.onChanged,
  });

  final Explo explo;
  final ExploPionnier pionnier;
  final ExploHost host;
  final String title;
  final VoidCallback onChanged;

  Future<void> _evaluate(BuildContext context) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => ExploFeedbackDialog(
        explo: explo,
        name: pionnier.name,
        section: host.name,
      ),
    );
    if (saved == true) onChanged();
  }

  Future<void> _remove(BuildContext context) async {
    final sure = await confirm(
      context,
      title: 'Retirer cette explo ?',
      message:
          'L’explo de ${pionnier.name} (${host.name}) n’a plus d’activité dans le calendrier : elle ne sera plus à replanifier.',
      action: 'Retirer',
    );
    if (!sure || !context.mounted) return;
    try {
      await context.readApp.deleteExplo(explo.id);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$title · ${_stateLabel(explo.state)}',
            style: theme.textTheme.titleSmall,
          ),
          for (final m in explo.meetings)
            Text(
              '${exploWhen(m)} · ${m.title}',
              style: theme.textTheme.bodySmall,
            ),
          if (explo.state == ExploState.undated) ...[
            Text(
              'Ses activités ont quitté le calendrier.',
              style: theme.textTheme.bodySmall,
            ),
            if (explo.canPlan)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => _remove(context),
                  child: const Text('Retirer'),
                ),
              ),
          ],
          if (explo.feedback case final feedback?)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Retour de ${feedback.by ?? host.name}, le ${frDate(feedback.on)}',
                    style: theme.textTheme.labelMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(feedback.text),
                ],
              ),
            )
          else if (explo.evaluated)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'La section a écrit son retour : ses animateurs, ceux des pionniers et le staff d’unité le lisent.',
                style: theme.textTheme.bodySmall,
              ),
            ),
          if (explo.canEvaluate)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => _evaluate(context),
                child: Text(
                  explo.evaluated ? 'Modifier le retour' : 'Écrire un retour',
                ),
              ),
            ),
        ],
      ),
    );
  }
}
