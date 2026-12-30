import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../schedule/schedule_texts.dart';
import '../scope.dart';

/// What the server takes as a feedback's length (server/explos.js).
const _maxFeedback = 4000;

/// « dim. 04/10 · 14:00 – 18:00 ».
String exploWhen(ExploMeeting m) =>
    scheduleWhen(m.fromDay, m.toDay, m.startsAt, m.endsAt);

/// Plans an explo of [pionnier] in one of [hosts], at activities of its own among [activities],
/// or changes those of [explo], or deletes it. [taken]: the activities the pionnier's other explos
/// hold. Pops true once done.
class ExploDialog extends StatefulWidget {
  const ExploDialog({
    super.key,
    required this.today,
    required this.pionnier,
    required this.hosts,
    required this.activities,
    required this.taken,
    this.explo,
  });

  final DateTime today;
  final ExploPionnier pionnier;
  final List<ExploHost> hosts;
  final List<ExploActivity> activities;
  final Set<int> taken;
  final Explo? explo;

  @override
  State<ExploDialog> createState() => _ExploDialogState();
}

class _ExploDialogState extends State<ExploDialog> with SavesForm {
  late int? _sectionId = widget.explo?.sectionId;
  late final _chosen = {
    for (final m in widget.explo?.meetings ?? const <ExploMeeting>[])
      ?m.activityId,
  };

  /// The meetings that left the schedule, which stay those of the explo.
  late final _kept = [
    for (final m in widget.explo?.meetings ?? const <ExploMeeting>[])
      if (m.activityId == null) m,
  ];

  /// The activities the explo holds: they stay to choose whatever the schedule made of them
  /// since, which the page may no longer offer.
  late final _held = <ExploActivity>[
    for (final m in widget.explo?.meetings ?? const <ExploMeeting>[])
      if (m.activityId case final id?)
        (
          id: id,
          fromDay: m.fromDay,
          toDay: m.toDay,
          startsAt: m.startsAt,
          endsAt: m.endsAt,
          title: m.title,
          sectionIds: [widget.explo!.sectionId],
        ),
  ];

  /// Those to choose from for the section, by date.
  List<ExploActivity> get _offered {
    final held = {for (final a in _held) a.id};
    return [
      ..._held,
      for (final a in widget.activities)
        if (!held.contains(a.id) &&
            !widget.taken.contains(a.id) &&
            a.sectionIds.contains(_sectionId))
          a,
    ]..sort((a, b) => a.fromDay.compareTo(b.fromDay));
  }

  Future<void> _delete() async {
    final sure = await confirm(
      context,
      title: 'Supprimer cette explo ?',
      message: widget.explo!.evaluated
          ? 'L’explo de ${widget.pionnier.name} et le retour que la section a écrit seront supprimés.'
          : 'L’explo de ${widget.pionnier.name} sera supprimée.',
      action: 'Supprimer',
    );
    if (!sure || !mounted) return;
    await save(() => context.readApp.deleteExplo(widget.explo!.id));
  }

  Widget _activity(ExploActivity a) => CheckboxListTile(
    contentPadding: EdgeInsets.zero,
    controlAffinity: ListTileControlAffinity.leading,
    value: _chosen.contains(a.id),
    title: Text(scheduleWhen(a.fromDay, a.toDay, a.startsAt, a.endsAt)),
    subtitle: Text(a.title),
    onChanged: (on) =>
        setState(() => on! ? _chosen.add(a.id) : _chosen.remove(a.id)),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final offered = _offered;
    final toCome = [
      for (final a in offered)
        if (!a.toDay.isBefore(widget.today)) a,
    ];
    final over = [
      for (final a in offered.reversed)
        if (a.toDay.isBefore(widget.today)) a,
    ];
    final missing = widget.pionnier.missingSectionIds.toSet();
    return FormDialog(
      title: widget.explo == null ? 'Planifier une explo' : 'Modifier l’explo',
      save:
          !busy &&
              _sectionId != null &&
              (_chosen.isNotEmpty || _kept.isNotEmpty)
          ? () => save(
              () => context.readApp.saveExplo(
                id: widget.explo?.id,
                personId: widget.pionnier.id,
                sectionId: _sectionId!,
                activityIds: _chosen.toList(),
              ),
            )
          : null,
      children: [
        if (error case final error?) FormError(error),
        Text(widget.pionnier.name, style: theme.textTheme.titleMedium),
        const SizedBox(height: 12),
        if (widget.explo == null) ...[
          Text('Dans quelle section ?', style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final host in widget.hosts)
                ChoiceChip(
                  label: Text(host.name),
                  selected: _sectionId == host.id,
                  onSelected: (_) => setState(() {
                    _sectionId = host.id;
                    _chosen.clear();
                  }),
                ),
            ],
          ),
          if (missing.isNotEmpty && missing.length < widget.hosts.length) ...[
            const SizedBox(height: 4),
            Text(
              'Pas encore explorées : ${[for (final host in widget.hosts)
                if (missing.contains(host.id)) host.name].join(', ')}.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ] else
          Text(
            widget.hosts.firstWhere((host) => host.id == _sectionId).name,
            style: theme.textTheme.titleSmall,
          ),
        if (_sectionId != null) ...[
          const SizedBox(height: 16),
          Text(
            'À quelles réunions, quels weekends ou quels camps ?',
            style: theme.textTheme.titleSmall,
          ),
          if (offered.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                widget.explo == null
                    ? 'Le Calendrier n’a ni réunion, ni weekend, ni camp libre pour cette section : le staff d’unité les y planifie.'
                    : 'Le Calendrier n’a plus ni réunion, ni weekend, ni camp pour cette section.',
              ),
            ),
          for (final a in toCome) _activity(a),
          if (over.isNotEmpty)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              shape: const Border(),
              collapsedShape: const Border(),
              initiallyExpanded: over.any((a) => _chosen.contains(a.id)),
              title: const Text('Activités passées'),
              subtitle: const Text('Pour noter une explo déjà faite.'),
              children: [for (final a in over) _activity(a)],
            ),
          if (_kept.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Faites, et depuis retirées du calendrier : ${_kept.map(exploWhen).join(', ')}.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ],
        if (widget.explo != null) ...[
          const SizedBox(height: 24),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const AppIcon(AppIcons.trash),
              label: const Text('Supprimer cette explo'),
              onPressed: busy ? null : _delete,
            ),
          ),
        ],
      ],
    );
  }
}

/// What a section writes of the explo of [name] in it, or changes of what it wrote. Pops true once
/// saved.
class ExploFeedbackDialog extends StatefulWidget {
  const ExploFeedbackDialog({
    super.key,
    required this.explo,
    required this.name,
    required this.section,
  });

  final Explo explo;
  final String name;
  final String section;

  @override
  State<ExploFeedbackDialog> createState() => _ExploFeedbackDialogState();
}

class _ExploFeedbackDialogState extends State<ExploFeedbackDialog>
    with SavesForm {
  late final _text = TextEditingController(text: widget.explo.feedback?.text);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FormDialog(
      title: 'Retour d’explo',
      save: busy
          ? null
          : () => save(
              () => context.readApp.saveExploFeedback(
                widget.explo.id,
                _text.text.trim(),
              ),
            ),
      children: [
        if (error case final error?) FormError(error),
        Text(widget.name, style: theme.textTheme.titleMedium),
        Text(
          '${widget.section} · ${widget.explo.meetings.map(exploWhen).join(', ')}',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _text,
          autofocus: true,
          minLines: 6,
          maxLines: null,
          maxLength: _maxFeedback,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Comment ça s’est passé ?',
            alignLabelWithHint: true,
            helperText:
                'Ce que le pionnier a pris en main, ce qui allait bien, ce qui reste à travailler. Lu par les animateurs de la section, ceux des pionniers et le staff d’unité.',
            helperMaxLines: 4,
          ),
        ),
        if (widget.explo.evaluated) ...[
          const SizedBox(height: 8),
          Text(
            'Enregistré vide, le retour est retiré.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ],
    );
  }
}
