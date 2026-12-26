import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/search.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../person_picker.dart';
import '../scope.dart';
import '../search_field.dart';
import '../shell.dart';
import 'attestations_dialogs.dart';

/// Which attestations of the year are shown, by where they stand.
enum _Shown {
  all('Toutes'),
  toSend('À envoyer'),
  sent('Envoyées'),
  stuck('Sans membre ou sans adresse');

  const _Shown(this.label);

  final String label;

  bool shows(Attestation a) => switch (this) {
    all => true,
    toSend => a.sendable && a.sentAt == null,
    sent => a.sentAt != null,
    stuck => !a.sendable,
  };
}

enum _Action { download, preview, send, choose, byName, emails, delete }

/// The fiscal attestations of the children, for the unit staff: the PDF of all of them that Les
/// Scouts send each spring is imported, cut into one per child, each going to the member of its
/// name, or to the one chosen for it; each is sent to the child's parents, or to the addresses typed
/// for it when Desk gives none, with a search and the attestations shown by where they stand.
class AttestationsScreen extends StatefulWidget {
  const AttestationsScreen({super.key});

  @override
  State<AttestationsScreen> createState() => _AttestationsScreenState();
}

class _AttestationsScreenState extends State<AttestationsScreen>
    with ReloadsWhenBack {
  AttestationsModule? _module;
  int? _year;
  List<Attestation>? _attestations;
  Object? _error;
  final _search = TextEditingController();
  var _shown = _Shown.all;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  void reload() => _load();

  Future<void> _load() async {
    final app = context.readApp;
    try {
      final module = await app.attestationsModule();
      final year = module.years.contains(_year)
          ? _year
          : module.years.firstOrNull;
      final attestations = module.unitStaff && year != null
          ? await app.attestations(year)
          : null;
      if (!mounted) return;
      setState(() {
        _module = module;
        _year = year;
        _attestations = attestations;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _choose(int year) async {
    setState(() {
      _year = year;
      _attestations = null;
    });
    await _load();
  }

  Future<void> _import() async {
    final file = await context.readApp.filePick.pdf();
    if (file == null || !mounted) return;
    final year = await showDialog<int>(
      context: context,
      builder: (_) => ImportAttestationsDialog(file: file),
    );
    if (year != null) _year = year;
    // Some may have been imported before an error.
    if (mounted) await _load();
  }

  Future<void> _send(int year, List<Attestation> attestations) async {
    await showDialog<void>(
      context: context,
      builder: (_) =>
          SendAttestationsDialog(year: year, attestations: attestations),
    );
    // Some may have been sent before it was closed.
    if (mounted) await _load();
  }

  Future<void> _act(_Action action, Attestation a) async {
    final app = context.readApp;
    final messenger = ScaffoldMessenger.of(context);
    try {
      switch (action) {
        case _Action.download:
          final pdf = await app.attestationPdf(a.id);
          await app.filePick.savePdf(
            'Attestation fiscale ${a.year} ${a.child}.pdf',
            pdf,
          );
        case _Action.preview:
          await showAttestationEmail(context, a);
        case _Action.send:
          await app.sendAttestation(a.id);
          messenger.showSnackBar(
            SnackBar(
              content: Text('Attestation envoyée à ${a.emailTo.join(', ')}.'),
            ),
          );
        case _Action.choose:
          final people = await app.attestationPeople();
          if (!mounted) return;
          final choice = await showDialog<PersonChoice>(
            context: context,
            builder: (_) => PersonPicker(
              title: 'Pour qui ?',
              intro:
                  'L’attestation de ${a.name}${a.birthDate == null ? '' : ' (date de naissance : ${frDate(a.birthDate!)})'} va au membre choisi et à ses parents.',
              people: people,
              selectedId: a.person?.id,
            ),
          );
          if (choice is! PickedPerson) return;
          await app.chooseAttestationMember(a.id, choice.person.id);
        case _Action.byName:
          await app.chooseAttestationMember(a.id, null);
        case _Action.emails:
          final saved = await showDialog<bool>(
            context: context,
            builder: (_) => AttestationEmailsDialog(attestation: a),
          );
          if (saved != true) return;
        case _Action.delete:
          final sure = await confirm(
            context,
            title: 'Supprimer l’attestation ?',
            message:
                'L’attestation de ${a.name} quitte l’application, et son PDF va à la corbeille du Google Drive ; importer à nouveau le PDF la rend.',
            action: 'Supprimer',
          );
          if (!sure) return;
          await app.deleteAttestation(a.id);
      }
    } catch (e) {
      if (mounted) showError(context, e);
    }
    if (mounted && action != _Action.download && action != _Action.preview) {
      await _load();
    }
  }

  Future<void> _deleteYear(int year, int count) async {
    final sure = await confirm(
      context,
      title: 'Supprimer les attestations $year ?',
      message:
          '${count == 1 ? 'L’attestation' : 'Les $count attestations'} des dépenses de $year quittent l’application, envoyées ou non, et leurs PDF vont à la corbeille du Google Drive.',
      action: 'Supprimer',
    );
    if (!sure || !mounted) return;
    try {
      await context.readApp.deleteAttestations(year);
    } catch (e) {
      if (mounted) showError(context, e);
    }
    if (mounted) await _load();
  }

  String _status(Attestation a) => switch (a) {
    Attestation(person: null, sendable: false) =>
      'Aucun membre de ce nom dans l’unité',
    Attestation(sendable: false) => 'Aucune adresse e-mail dans Desk',
    Attestation(sentAt: final at?, sentTo: final to) =>
      'Envoyée le ${frDate(at)} à ${to!.join(', ')}',
    _ => 'Pas encore envoyée',
  };

  Widget _tile(AttestationsModule module, Attestation a) {
    final theme = Theme.of(context);
    final person = a.person;
    final otherName =
        person != null &&
        !(matches(person.name, a.name) && matches(a.name, person.name));
    final stuck = !a.sendable;
    final about = [
      if (otherName) 'Sur l’attestation : ${a.name}',
      ...?person?.sections,
      if (a.chosen) 'choisi à la main',
      if (a.emailsTyped) 'Encodé à la main : ${a.emailTo.join(', ')}',
    ].join(' · ');
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      leading: a.sentAt != null
          ? Icon(LineIcons.check, color: theme.colorScheme.secondary)
          : DuoIcon(
              DuoIcons.certificate,
              color: stuck ? theme.colorScheme.error : null,
            ),
      title: Text(a.child),
      subtitle: Text.rich(
        TextSpan(
          text: about.isEmpty ? null : '$about\n',
          children: [
            TextSpan(
              text: _status(a),
              style: TextStyle(
                color: stuck
                    ? theme.colorScheme.error
                    : a.sentAt != null
                    ? theme.colorScheme.secondary
                    : null,
              ),
            ),
          ],
        ),
      ),
      trailing: PopupMenuButton<_Action>(
        icon: const Icon(LineIcons.dotsThreeVertical),
        tooltip: 'Actions pour ${a.child}',
        onSelected: (action) => _act(action, a),
        itemBuilder: (_) => [
          const PopupMenuItem(
            value: _Action.download,
            child: Text('Télécharger le PDF'),
          ),
          if (person != null || a.sendable)
            const PopupMenuItem(
              value: _Action.preview,
              child: Text('Aperçu de l’e-mail'),
            ),
          if (module.mail && a.sendable)
            PopupMenuItem(
              value: _Action.send,
              child: Text(a.sentAt == null ? 'Envoyer' : 'Envoyer à nouveau'),
            ),
          const PopupMenuItem(
            value: _Action.choose,
            child: Text('Choisir le membre'),
          ),
          if (a.chosen)
            const PopupMenuItem(
              value: _Action.byName,
              child: Text('Revenir au membre de son nom'),
            ),
          if (a.emailsTyped || !a.sendable)
            PopupMenuItem(
              value: _Action.emails,
              child: Text(
                a.emailsTyped
                    ? 'Modifier les adresses e-mail'
                    : 'Encoder des adresses e-mail',
              ),
            ),
          const PopupMenuItem(value: _Action.delete, child: Text('Supprimer')),
        ],
      ),
    );
  }

  List<Widget> _yearPage(
    AttestationsModule module,
    int year,
    List<Attestation> all,
  ) {
    final theme = Theme.of(context);
    final toSend = all.where(_Shown.toSend.shows).length;
    final sent = all.where(_Shown.sent.shows).length;
    final stuck = all.where(_Shown.stuck.shows).length;
    final shown = [
      for (final a in all)
        if (_shown.shows(a) &&
            matches('${a.person?.name ?? ''} ${a.name}', _search.text))
          a,
    ];
    return [
      const SizedBox(height: 16),
      Text(
        [
          '${all.length == 1 ? 'Une attestation' : '${all.length} attestations'} des dépenses de $year',
          '$sent envoyée${sent > 1 ? 's' : ''}',
          '$toSend à envoyer',
          if (stuck > 0) '$stuck sans membre ou sans adresse',
        ].join(' · '),
      ),
      if (stuck > 0)
        Text(
          'Pour une attestation sans membre, choisissez le membre dans son menu ; sans adresse, ajoutez-la dans Desk puis importez à nouveau le fichier de Desk, dans le module Membres. Dans les deux cas, vous pouvez aussi encoder une ou plusieurs adresses e-mail à la main, dans son menu.',
          style: theme.textTheme.bodySmall,
        ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          FilledButton.icon(
            icon: const DuoIcon(DuoIcons.paperPlaneTilt),
            label: const Text('Envoyer les attestations'),
            onPressed: !module.mail || !all.any((a) => a.sendable)
                ? null
                : () => _send(year, all),
          ),
          TextButton.icon(
            icon: const DuoIcon(DuoIcons.trash),
            label: Text('Supprimer les attestations $year'),
            onPressed: () => _deleteYear(year, all.length),
          ),
        ],
      ),
      if (!module.mail)
        Text(
          'Ce serveur n’envoie pas d’e-mails.',
          style: theme.textTheme.bodySmall,
        ),
      const SizedBox(height: 16),
      SearchField(
        _search,
        label: 'Rechercher un membre',
        onChanged: () => setState(() {}),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final s in _Shown.values)
            ChoiceChip(
              label: Text('${s.label} (${all.where(s.shows).length})'),
              selected: s == _shown,
              onSelected: (_) => setState(() => _shown = s),
            ),
        ],
      ),
      if (shown.isEmpty)
        const Padding(
          padding: EdgeInsets.only(top: 16),
          child: Text('Aucune attestation ne correspond.'),
        ),
      for (final a in shown) _tile(module, a),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final module = _module;
    if (module == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : PageBody(children: [Text(errorText(_error!))]);
    }
    final year = _year;
    final attestations = _attestations;
    return RefreshIndicator(
      onRefresh: _load,
      child: PageBody(
        children: [
          if (!module.unitStaff && !module.linked) ...[
            const Text(
              'Votre compte n’est relié à aucun membre de l’unité, les Attestations ne savent donc pas encore si vous êtes du staff d’unité. Un administrateur le relie à votre fiche dans le mode admin, onglet « Utilisateurs ».',
            ),
            if (context.app.user!.isAdmin) ...[
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  icon: const DuoIcon(DuoIcons.link),
                  label: const Text('Relier mon compte à un membre'),
                  onPressed: () => context.go('/admin/users'),
                ),
              ),
            ],
          ] else if (!module.unitStaff)
            const Text(
              'Les Attestations, les attestations fiscales envoyées aux parents, sont ouvertes au staff d’unité.',
            )
          else ...[
            const Text(
              'Chaque printemps, les Scouts envoient à l’unité un PDF de toutes les attestations fiscales de l’année précédente. Importé ici, il est découpé par enfant : chaque attestation va au membre de son nom, et part par e-mail à ses parents.',
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                icon: const DuoIcon(DuoIcons.fileArrowUp),
                label: const Text('Importer le PDF des attestations'),
                onPressed: module.driveLinked ? _import : null,
              ),
            ),
            if (!module.driveLinked)
              Text(
                'Les attestations vont dans le Google Drive de l’unité, et aucun n’est relié : un administrateur en relie un dans le mode admin, sous « Drive ».',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            if (module.years.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 16),
                child: Text('Aucune attestation importée pour l’instant.'),
              )
            else ...[
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final y in module.years)
                    ChoiceChip(
                      label: Text('$y'),
                      selected: y == year,
                      onSelected: (_) => _choose(y),
                    ),
                ],
              ),
              if (attestations == null || year == null)
                Padding(
                  padding: const EdgeInsets.only(top: 24),
                  child: _error == null
                      ? const Center(child: CircularProgressIndicator())
                      : Text(errorText(_error!)),
                )
              else
                ..._yearPage(module, year, attestations),
            ],
          ],
        ],
      ),
    );
  }
}
