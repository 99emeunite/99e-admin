import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/search.dart';
import '../dialogs.dart';
import '../members/section_screen.dart';
import '../schedule/schedule_texts.dart';
import '../scope.dart';
import '../search_field.dart';
import 'host_pill.dart';

/// What the server takes as a feedback's length (server/explos.js).
const _maxFeedback = 4000;

/// « dim. 04/10 · 14:00 – 18:00 ».
String exploWhen(ExploMeeting m) =>
    scheduleWhen(m.fromDay, m.toDay, m.startsAt, m.endsAt);

/// Sends pionniers in explo at [activity]: one of the sections it is for, then those who explore
/// it there, among the pionniers the member plans for, section after section. Those the section
/// already takes in at the activity come first and those another section takes in come last;
/// between them, those who have no explo in the section's branch, then those who have none in the
/// section. Pops true once saved.
class ExploPlanDialog extends StatefulWidget {
  const ExploPlanDialog({
    super.key,
    required this.page,
    required this.activity,
  });

  final ExplosPage page;
  final ExploActivity activity;

  @override
  State<ExploPlanDialog> createState() => _ExploPlanDialogState();
}

class _ExploPlanDialogState extends State<ExploPlanDialog> with SavesForm {
  final _search = TextEditingController();

  late final _hosts = [
    for (final host in widget.page.hosts)
      if (widget.activity.sectionIds.contains(host.id)) host,
  ];
  late final _pionniers = {
    for (final poste in widget.page.postes)
      if (poste.plans)
        for (final pionnier in poste.pionniers) pionnier.id: pionnier,
  }.values.toList();

  /// Where each pionnier is at the activity as the page has it: the list keeps its order while
  /// they are ticked.
  late final _saved = {
    for (final explo in widget.page.explos)
      if (explo.meetings.any((m) => m.activityId == widget.activity.id))
        explo.personId: explo.sectionId,
  };
  late final _placed = {
    for (final pionnier in _pionniers) pionnier.id: ?_saved[pionnier.id],
  };
  late final _before = {..._placed};
  late int? _sectionId = _hosts.length == 1 ? _hosts.single.id : null;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  ExploState? _state(ExploPionnier pionnier, ExploHost host) =>
      exploStateIn(widget.page, pionnier.id, host.id);

  /// Those the search leaves, the ones [section] already takes in on top, then the ones to send first.
  List<ExploPionnier> _listed(ExploHost section) {
    int rank(ExploPionnier p) =>
        switch (_saved[p.id]) {
          null => 0,
          final id when id == section.id => -4,
          _ => 4,
        } +
        (widget.page.hosts.any(
              (host) =>
                  host.branch == section.branch && _state(p, host) != null,
            )
            ? 2
            : 0) +
        (_state(p, section) != null ? 1 : 0);
    final ranks = {for (final p in _pionniers) p.id: rank(p)};
    return [
      for (final p in _pionniers)
        if (matches([p.name, ?p.totem].join(' '), _search.text)) p,
    ]..sort(
      (a, b) => ranks[a.id] != ranks[b.id]
          ? ranks[a.id]! - ranks[b.id]!
          : _pionniers.indexOf(a) - _pionniers.indexOf(b),
    );
  }

  Widget _pionnier(ExploPionnier pionnier) {
    final theme = Theme.of(context);
    final elsewhere = _placed[pionnier.id];
    final explored = [
      for (final host in widget.page.hosts)
        if (_state(pionnier, host) case final state?)
          HostPill(host, state: state),
    ];
    return CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      value: elsewhere == _sectionId,
      title: NameWithTotem(pionnier.name, pionnier.totem),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            [
              if (pionnier.year case final year?) '${ordinal(year)} année',
              if (explored.isEmpty) 'aucune explo jusqu’ici',
              if (elsewhere != null && elsewhere != _sectionId)
                'à cette activité : ${widget.page.hosts.firstWhere((host) => host.id == elsewhere).name}',
            ].join(' · '),
            style: theme.textTheme.bodySmall,
          ),
          if (explored.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Wrap(spacing: 4, runSpacing: 4, children: explored),
            ),
        ],
      ),
      onChanged: (on) => setState(
        () => on!
            ? _placed[pionnier.id] = _sectionId!
            : _placed.remove(pionnier.id),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final activity = widget.activity;
    final section = _hosts.where((host) => host.id == _sectionId).firstOrNull;
    final listed = section == null ? const <ExploPionnier>[] : _listed(section);
    return FormDialog(
      title: 'Envoyer en explo',
      save: !busy && !mapEquals(_placed, _before)
          ? () => save(() => context.readApp.placeExplos(activity.id, _placed))
          : null,
      children: [
        if (error case final error?) FormError(error),
        Text(activity.title, style: theme.textTheme.titleMedium),
        Text(
          scheduleWhen(
            activity.fromDay,
            activity.toDay,
            activity.startsAt,
            activity.endsAt,
          ),
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        Text('Dans quelle section ?', style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final host in _hosts)
              ChoiceChip(
                label: Text(switch (_placed.values
                    .where((id) => id == host.id)
                    .length) {
                  0 => host.name,
                  final sent => '${host.name} · $sent',
                }),
                selected: _sectionId == host.id,
                selectedColor: hostColor(host.branch),
                side: BorderSide(color: hostColor(host.branch), width: 1.5),
                onSelected: (_) => setState(() => _sectionId = host.id),
              ),
          ],
        ),
        if (section != null) ...[
          const SizedBox(height: 16),
          Text('Quels pionniers ?', style: theme.textTheme.titleSmall),
          if (_pionniers.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('Aucun pionnier dans tes sections cette année.'),
            )
          else ...[
            const SizedBox(height: 8),
            SearchField(
              _search,
              label: 'Rechercher par nom ou par totem',
              onChanged: () => setState(() {}),
            ),
            if (listed.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 16),
                child: Text('Aucun pionnier ne correspond.'),
              ),
            for (final pionnier in listed) _pionnier(pionnier),
          ],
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
