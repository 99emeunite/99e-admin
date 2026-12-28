import 'dart:async';

import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/models.dart';
import '../branch_logo.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../scope.dart';
import '../shell.dart';
import 'task_description.dart';
import 'task_icons.dart';
import 'task_texts.dart';

/// Proposes [turn] to other sections, by a notification to those of [invitable] the member picks, by
/// a QR code and by a link, and closes once an animateur of one has taken the turn over; closed before that, the offer stands.
class OfferDialog extends StatefulWidget {
  const OfferDialog({
    super.key,
    required this.turn,
    required this.task,
    required this.invitable,
  });

  final TaskTurn turn;
  final Task task;
  final List<Section> invitable;

  @override
  State<OfferDialog> createState() => _OfferDialogState();
}

class _OfferDialogState extends State<OfferDialog> {
  String? _link;
  String? _error;
  Timer? _asking;
  final _picked = <int>{};

  /// Those told since the dialog opened.
  final _invited = <int>{};
  var _inviting = false;

  @override
  void initState() {
    super.initState();
    _offer();
  }

  @override
  void dispose() {
    _asking?.cancel();
    super.dispose();
  }

  Future<void> _offer() async {
    final app = context.readApp;
    try {
      final token = await app.offerTurn(widget.turn.id);
      if (!mounted) return;
      setState(() => _link = app.offerLink(token));
      _asking = Timer.periodic(const Duration(seconds: 3), (_) => _taken());
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  /// Closes once the offer is over: the turn is another section's.
  Future<void> _taken() async {
    final TasksPage page;
    try {
      page = await context.readApp.tasks();
    } catch (_) {
      // Asked again in a moment.
      return;
    }
    final now = page.turns.where((t) => t.id == widget.turn.id).firstOrNull;
    if (mounted && now?.offer == null) Navigator.pop(context);
  }

  Future<void> _invite() async {
    final picked = _picked.toList();
    setState(() => _inviting = true);
    try {
      await context.readApp.inviteToTurn(widget.turn.id, picked);
      if (!mounted) return;
      setState(() {
        _invited.addAll(picked);
        _picked.clear();
      });
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _inviting = false);
    }
  }

  List<Widget> _invitations() {
    final theme = Theme.of(context);
    return [
      Text('Proposer à d’autres sections', style: theme.textTheme.titleSmall),
      const SizedBox(height: 4),
      const Text(
        'Leurs animateurs reçoivent une notification. La première section qui accepte reprend ce tour, et peut te donner un des siens en retour.',
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final s in widget.invitable)
            FilterChip(
              label: Text(
                _invited.contains(s.id) ? '${s.name} · prévenue' : s.name,
              ),
              selected: _picked.contains(s.id),
              onSelected: _invited.contains(s.id)
                  ? null
                  : (on) => setState(
                      () => on ? _picked.add(s.id) : _picked.remove(s.id),
                    ),
            ),
        ],
      ),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.icon(
          icon: const AppIcon(AppIcons.bell),
          label: const Text('Envoyer la proposition'),
          onPressed: _picked.isEmpty || _inviting ? null : _invite,
        ),
      ),
      const SizedBox(height: 24),
      Text('Ou par un QR code', style: theme.textTheme.titleSmall),
      const SizedBox(height: 8),
    ];
  }

  Future<void> _withdraw() async {
    try {
      await context.readApp.withdrawOffer(widget.turn.id);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final link = _link;
    return ScreenDialog(
      title: 'Échanger ce tour',
      close: 'Fermer : la proposition reste ouverte',
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.task.name,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge,
            ),
            Text(
              '${turnWhen(widget.task, widget.turn)}\n${widget.turn.section}',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            if (_error != null)
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: TextStyle(color: theme.colorScheme.error),
              )
            else if (link == null)
              const Center(child: CircularProgressIndicator())
            else ...[
              if (widget.invitable.isNotEmpty) ..._invitations(),
              Center(
                // Dark on light whatever the theme: a phone's camera reads it so.
                child: QrImageView(
                  data: link,
                  size: 240,
                  backgroundColor: Colors.white,
                  semanticsLabel: 'QR code de la proposition',
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Un animateur d’une autre section scanne ce code avec l’appareil photo de son téléphone, ou ouvre le lien : sa section reprend ce tour, et peut te donner un des siens en retour. C’est fait dès qu’il accepte.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              SelectableText(
                link,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const AppIcon(AppIcons.copy),
                label: const Text('Copier le lien'),
                onPressed: () => Clipboard.setData(ClipboardData(text: link)),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _withdraw,
                child: const Text('Retirer la proposition'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Where the link of an offer leads: the turn proposed, which an animateur of another section
/// takes over for their section, giving one of its turns to come in return if they wish.
class OfferScreen extends StatefulWidget {
  const OfferScreen({super.key, required this.token});

  final String token;

  @override
  State<OfferScreen> createState() => _OfferScreenState();
}

class _OfferScreenState extends State<OfferScreen> {
  TurnOffer? _offer;
  Object? _error;
  int? _sectionId;

  /// The turn given in return; 0 for none.
  var _turnId = 0;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final offer = await context.readApp.turnOffer(widget.token);
      if (!mounted) return;
      setState(() {
        _offer = offer;
        _sectionId = offer.sections.firstOrNull?.id;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _accept() async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    final swapped = _turnId != 0;
    try {
      await context.readApp.acceptOffer(
        widget.token,
        sectionId: _sectionId!,
        turnId: swapped ? _turnId : null,
      );
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            swapped
                ? 'Les deux tours sont échangés.'
                : 'Ce tour est maintenant celui de ta section.',
          ),
        ),
      );
      context.go('/tasks');
    } catch (e) {
      if (!mounted) return;
      showError(context, e);
      setState(() => _busy = false);
      await _load();
    }
  }

  List<Widget> _body(TurnOffer offer) {
    final theme = Theme.of(context);
    Task taskOf(TaskTurn turn) =>
        offer.tasks.firstWhere((t) => t.id == turn.taskId);
    final theirs = [
      for (final t in offer.turns)
        if (t.sectionId == _sectionId) t,
    ];
    return [
      Row(
        children: [
          BranchLogo(offer.turn.branch, size: 40),
          const SizedBox(width: 12),
          Expanded(child: Text('${offer.turn.section} propose ce tour :')),
        ],
      ),
      Card.outlined(
        margin: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              leading: TaskBadge(taskOf(offer.turn).fixed, size: 40),
              title: Text(taskOf(offer.turn).name),
              subtitle: Text(turnWhen(taskOf(offer.turn), offer.turn)),
            ),
            if (taskOf(offer.turn).description != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: TaskDescriptionButton(taskOf(offer.turn)),
              ),
          ],
        ),
      ),
      if (offer.own)
        const Text(
          'C’est un tour de ta section : c’est à un animateur d’une autre section d’ouvrir ce lien.',
        )
      else if (offer.sections.isEmpty)
        const Text(
          'Seul un animateur d’une autre section peut reprendre ce tour, pour sa section.',
        )
      else ...[
        if (offer.sections.length > 1)
          DropdownButtonFormField<int>(
            initialValue: _sectionId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Pour la section'),
            items: [
              for (final s in offer.sections)
                DropdownMenuItem(value: s.id, child: Text(s.name)),
            ],
            onChanged: (id) => setState(() {
              _sectionId = id;
              _turnId = 0;
            }),
          )
        else
          Text('${offer.sections.single.name} le reprend.'),
        const SizedBox(height: 16),
        Text('En retour', style: theme.textTheme.titleSmall),
        RadioGroup<int>(
          groupValue: _turnId,
          onChanged: (id) => setState(() => _turnId = id!),
          child: Column(
            children: [
              const RadioListTile<int>(
                contentPadding: EdgeInsets.zero,
                value: 0,
                title: Text('Rien : reprendre ce tour, simplement'),
              ),
              for (final t in theirs)
                RadioListTile<int>(
                  contentPadding: EdgeInsets.zero,
                  value: t.id,
                  secondary: TaskBadge(taskOf(t).fixed),
                  title: Text('Donner : ${taskOf(t).name}'),
                  subtitle: Text(turnWhen(taskOf(t), t)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            icon: const AppIcon(AppIcons.arrowsLeftRight),
            label: Text(
              _turnId == 0 ? 'Reprendre ce tour' : 'Échanger les deux tours',
            ),
            onPressed: _busy ? null : _accept,
          ),
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final offer = _offer;
    return Scaffold(
      appBar: PageBar(title: const Text('Échange de tour')),
      body: _error != null
          ? PageBody(children: [Text(errorText(_error!))])
          : offer == null
          ? const Center(child: CircularProgressIndicator())
          : PageBody(children: _body(offer)),
    );
  }
}
