import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../data/app_state.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../members/section_screen.dart';
import '../messages.dart';
import '../scope.dart';

/// Invites those checked among [people], all of them at first, or those of one section, one after
/// the other. It stays open when a code is to pass on, for lack of an e-mail to its animateur; those
/// invited stay so when one fails.
class InviteManyDialog extends StatefulWidget {
  const InviteManyDialog({super.key, required this.people});

  /// Each an animateur without an account or a valid invite.
  final List<PersonSummary> people;

  @override
  State<InviteManyDialog> createState() => _InviteManyDialogState();
}

class _InviteManyDialogState extends State<InviteManyDialog> {
  static const _everySection = '';

  late final _sections = {for (final p in widget.people) ...p.sections}.toList()
    ..sort();
  late final _checked = {for (final p in widget.people) p.id};
  final _invited = <int, NewInvite>{};
  var _section = _everySection;
  var _busy = false;
  String? _error;

  List<PersonSummary> get _shown => [
    for (final p in widget.people)
      if (_section == _everySection || p.sections.contains(_section)) p,
  ];

  List<PersonSummary> get _chosen => [
    for (final p in _shown)
      if (_checked.contains(p.id) && !_invited.containsKey(p.id)) p,
  ];

  static bool _emailed(NewInvite i) =>
      i.emailTo != null && i.emailError == null;

  Future<void> _invite() async {
    final app = context.readApp;
    setState(() {
      _busy = true;
      _error = null;
    });
    for (final p in _chosen) {
      try {
        final invite = await app.createInvite(personId: p.id);
        // Closed meanwhile: the others are not invited.
        if (!mounted) return;
        setState(() => _invited[p.id] = invite);
      } catch (e) {
        if (mounted) {
          setState(() {
            _busy = false;
            _error = '${p.name} : ${errorText(e)}';
          });
        }
        return;
      }
    }
    if (!_invited.values.every(_emailed)) {
      setState(() => _busy = false);
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _invited.length == 1
              ? '1 invitation envoyée par e-mail.'
              : '${_invited.length} invitations envoyées par e-mail.',
        ),
      ),
    );
    Navigator.pop(context);
  }

  String _state(PersonSummary p) => switch (_invited[p.id]) {
    null => p.email ?? 'Aucune adresse e-mail dans Desk : code à transmettre',
    final i when _emailed(i) => 'Invitation envoyée à ${i.emailTo}',
    final i => [
      if (i.emailError case final error?) errorText(error),
      'Code à transmettre : ${spacedCode(i.code)}',
    ].join('\n'),
  };

  Widget _name(PersonSummary p) =>
      NameWithTotem(p.name, bothTotems(p.totem, p.cubTotem));

  Widget _about(PersonSummary p) =>
      Text('${p.sections.join(', ')}\n${_state(p)}');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shown = _shown;
    final chosen = _chosen;
    final toPassOn = _invited.values.where((i) => !_emailed(i)).length;
    return ScreenDialog(
      title: 'Invitations',
      close: 'Fermer',
      actions: [
        FilledButton(
          onPressed: _busy || chosen.isEmpty ? null : _invite,
          child: Text(
            _busy ? 'Encore ${chosen.length}…' : 'Inviter (${chosen.length})',
          ),
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_busy) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text(
                _error!,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  !_busy && toPassOn > 0
                      ? '${toPassOn == 1 ? 'Un code n’est pas parti' : '$toPassOn codes ne sont pas partis'} par e-mail : transmettez-${toPassOn == 1 ? 'le' : 'les'} vous-même. La page « Invitations » ${toPassOn == 1 ? 'le' : 'les'} montre aussi.'
                      : 'Les animateurs sans compte ni invitation en cours. Chacun reçoit son code par e-mail, si Desk donne son adresse et si ce serveur envoie des e-mails.',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: _section,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Section'),
                  items: [
                    const DropdownMenuItem(
                      value: _everySection,
                      child: Text('Toutes les sections'),
                    ),
                    for (final s in _sections)
                      DropdownMenuItem(value: s, child: Text(s)),
                  ],
                  onChanged: _busy
                      ? null
                      : (s) => setState(() => _section = s!),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton(
                      onPressed: _busy || chosen.isEmpty
                          ? null
                          : () => setState(
                              () => _checked.removeAll(shown.map((p) => p.id)),
                            ),
                      child: const Text('Tout décocher'),
                    ),
                    TextButton(
                      onPressed:
                          _busy || shown.every((p) => _checked.contains(p.id))
                          ? null
                          : () => setState(
                              () => _checked.addAll(shown.map((p) => p.id)),
                            ),
                      child: const Text('Tout cocher'),
                    ),
                  ],
                ),
                for (final p in shown)
                  if (_invited.containsKey(p.id))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const SizedBox(
                        width: 40,
                        child: Icon(LineIcons.check),
                      ),
                      title: _name(p),
                      subtitle: _about(p),
                    )
                  else
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _checked.contains(p.id),
                      title: _name(p),
                      subtitle: _about(p),
                      onChanged: _busy
                          ? null
                          : (on) => setState(
                              () => on!
                                  ? _checked.add(p.id)
                                  : _checked.remove(p.id),
                            ),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
