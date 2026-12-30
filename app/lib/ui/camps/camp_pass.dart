import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../rich_text.dart';
import '../scope.dart';

const _federationPages = [
  (
    'Le PASS sur lesscouts.be',
    '/fr/site-equipes-d-unite/etre-garant-du-scoutisme/pass',
  ),
  (
    'La pédagogie sur lesscouts.be',
    '/fr/le-scoutisme/la-federation-les-scouts/notre-pedagogie',
  ),
];

const scoutMethodName = 'Méthode scoute';
const scoutAmbitionName = 'Ambition éducative';
const scoutValuesName = 'Valeurs scoutes';

// The words of the labels of « Créez votre PASS » (Les Scouts, September 2024), in its order.
String scoutMethodText(ScoutMethod method) => switch (method) {
  ScoutMethod.relationship => 'La relation éducative',
  ScoutMethod.action => 'L’action',
  ScoutMethod.smallGroup => 'Le petit groupe',
  ScoutMethod.discovery => 'La découverte',
  ScoutMethod.adherence => 'L’adhésion aux valeurs',
  ScoutMethod.symbolism => 'La symbolique',
  ScoutMethod.nature => 'La nature',
  ScoutMethod.community => 'L’engagement dans la communauté',
};

String scoutAmbitionText(ScoutAmbition ambition) => switch (ambition) {
  ScoutAmbition.confident => 'Confiante',
  ScoutAmbition.sociable => 'Sociable',
  ScoutAmbition.autonomous => 'Autonome et libre',
  ScoutAmbition.inner => 'Intérieure',
  ScoutAmbition.partner => 'Partenaire et solidaire',
  ScoutAmbition.critical => 'Consciente et critique',
  ScoutAmbition.balanced => 'Équilibrée',
};

String scoutValueText(ScoutValue value) => switch (value) {
  ScoutValue.trust => 'Confiance',
  ScoutValue.welcome => 'Accueil',
  ScoutValue.equity => 'Équité',
  ScoutValue.fraternity => 'Fraternité',
  ScoutValue.curiosity => 'Curiosité',
  ScoutValue.commitment => 'Engagement',
  ScoutValue.justice => 'Justice',
  ScoutValue.optimism => 'Optimisme',
  ScoutValue.fulfilment => 'Épanouissement',
  ScoutValue.solidarity => 'Solidarité',
  ScoutValue.responsibility => 'Responsabilité',
  ScoutValue.loyalty => 'Loyauté',
  ScoutValue.perseverance => 'Persévérance',
  ScoutValue.respectForOthers => 'Respect des autres',
  ScoutValue.sharing => 'Partage',
  ScoutValue.selfRespect => 'Respect de soi',
  ScoutValue.service => 'Service',
  ScoutValue.respectForNature => 'Respect de la nature',
};

/// What the PASS ties [a] to, in the words of its labels.
List<String> passWords(CampActivity a) => [
  if (a.method case final method?) scoutMethodText(method),
  if (a.ambition case final ambition?) scoutAmbitionText(ambition),
  ...a.values.map(scoutValueText),
];

/// Opens what Les Scouts say of the PASS and of their pedagogy.
class PassLinks extends StatelessWidget {
  const PassLinks({super.key});

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    children: [
      for (final (label, path) in _federationPages)
        TextButton.icon(
          icon: const AppIcon(AppIcons.link),
          label: Text(label),
          onPressed: () => launchUrl(
            Uri.https('www.lesscouts.be', path),
            mode: LaunchMode.externalApplication,
          ),
        ),
    ],
  );
}

/// Chooses one of [all] for an activity, or none.
class PassField<T> extends StatelessWidget {
  const PassField({
    super.key,
    required this.name,
    this.helper,
    required this.all,
    required this.text,
    required this.chosen,
    required this.onChanged,
  });

  final String name;
  final String? helper;
  final List<T> all;
  final String Function(T) text;
  final T? chosen;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: DropdownButtonFormField<T?>(
      initialValue: chosen,
      isExpanded: true,
      decoration: InputDecoration(labelText: name, helperText: helper),
      items: [
        DropdownMenuItem<T?>(child: const Text('Aucune')),
        for (final one in all)
          DropdownMenuItem<T?>(value: one, child: Text(text(one))),
      ],
      onChanged: onChanged,
    ),
  );
}

/// The PASS of the camp of [planning], for its organizers: what they intend for their scouts, and
/// how much of scouting the activities of its days put to work.
class CampPass extends StatelessWidget {
  const CampPass({super.key, required this.planning, required this.onEdit});

  final CampPlanning planning;
  final VoidCallback onEdit;

  List<Widget> _covered<T>(
    ThemeData theme,
    String name,
    List<T> all,
    String Function(T) text,
    List<T> Function(CampActivity) of,
  ) {
    final times = {
      for (final one in all)
        one: planning.activities
            .where((a) => a.day != null && of(a).contains(one))
            .length,
    };
    final there = [
      for (final one in all)
        if (times[one]! > 0) '${text(one)} (${times[one]})',
    ];
    final missing = [
      for (final one in all)
        if (times[one] == 0) text(one),
    ];
    return [
      const SizedBox(height: 16),
      Text(
        '$name · ${there.length} sur ${all.length}',
        style: theme.textTheme.titleSmall,
      ),
      if (there.isNotEmpty) Text(there.join(' · ')),
      if (missing.isNotEmpty)
        Text(
          'Pas encore dans le programme : ${missing.join(', ')}.',
          style: theme.textTheme.bodySmall,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tied = planning.activities.any(
      (a) => a.day != null && passWords(a).isNotEmpty,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 32),
        Text('PASS', style: theme.textTheme.titleLarge),
        const SizedBox(height: 4),
        Text(
          'Le Plan d’Animation de Section Scoute de la fédération Les Scouts : quelques intentions pour aider les scouts à grandir, et un programme qui met en œuvre tous les fondamentaux du scoutisme. Les participants ne le voient pas.',
          style: theme.textTheme.bodySmall,
        ),
        const PassLinks(),
        Row(
          children: [
            Expanded(
              child: Text('Nos intentions', style: theme.textTheme.titleMedium),
            ),
            IconButton(
              tooltip: 'Modifier les intentions',
              icon: const AppIcon(AppIcons.pencilSimple),
              onPressed: onEdit,
            ),
          ],
        ),
        if (planning.intentions case final intentions?) ...[
          const Text(
            'Pour aider nos scouts à grandir, d’ici la fin du camp, nous souhaitons :',
          ),
          RichTextView(intentions, key: ValueKey(intentions)),
        ] else
          const Text('Pas encore définies.'),
        const SizedBox(height: 16),
        Text(
          'Les fondamentaux dans le programme',
          style: theme.textTheme.titleMedium,
        ),
        if (!tied)
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text(
              'Aucune activité du planning n’est encore reliée aux fondamentaux. Ouvre une activité pour lui choisir un élément de la méthode scoute, un objectif de l’ambition éducative et des valeurs scoutes.',
            ),
          )
        else ...[
          ..._covered(
            theme,
            scoutMethodName,
            ScoutMethod.values,
            scoutMethodText,
            (a) => [?a.method],
          ),
          ..._covered(
            theme,
            scoutAmbitionName,
            ScoutAmbition.values,
            scoutAmbitionText,
            (a) => [?a.ambition],
          ),
          ..._covered(
            theme,
            scoutValuesName,
            ScoutValue.values,
            scoutValueText,
            (a) => a.values,
          ),
        ],
      ],
    );
  }
}

/// Writes what the organizers of the camp of [planning] intend for their scouts; pops true once
/// saved.
class CampIntentionsDialog extends StatefulWidget {
  const CampIntentionsDialog({super.key, required this.planning});

  final CampPlanning planning;

  @override
  State<CampIntentionsDialog> createState() => _CampIntentionsDialogState();
}

class _CampIntentionsDialogState extends State<CampIntentionsDialog>
    with SavesForm {
  late final _intentions = richTextController(widget.planning.intentions);

  @override
  void dispose() {
    _intentions.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FormDialog(
    title: 'Nos intentions',
    save: busy
        ? null
        : () => save(
            () => context.readApp.saveCampIntentions(
              widget.planning.camp.id,
              richTextOf(_intentions),
            ),
          ),
    children: [
      if (error case final error?) FormError(error),
      const Text(
        'Pour aider nos scouts à grandir, d’ici la fin du camp, nous souhaitons…',
      ),
      const SizedBox(height: 8),
      RichTextField(controller: _intentions, label: 'Intentions'),
      const SizedBox(height: 8),
      Text(
        'Quelques objectifs qui ont du sens pour tout le staff, d’après ce que tu sais de la section et de chaque scout. Vérifie ensuite que le programme permet de les atteindre.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ],
  );
}
