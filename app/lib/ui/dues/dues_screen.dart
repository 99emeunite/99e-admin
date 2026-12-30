import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/search.dart';
import '../compta/balance_figures.dart';
import '../email_template.dart';
import '../icons.dart';
import '../members/section_screen.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../search_field.dart';
import '../shell.dart';
import '../year_bar.dart';
import 'dues_dialogs.dart';
import 'dues_emails.dart';
import 'dues_payment.dart';

/// Which members of the preview are shown, by where they stand with their dues.
enum _Shown {
  all('Tous'),
  paid('Payé'),
  unpaid('Non payé'),
  toGenerate('À générer'),
  offRule('Montant hors règle');

  const _Shown(this.label);

  final String label;

  bool shows(DuesMember m) => switch (this) {
    all => true,
    paid => m.dues.isNotEmpty && !m.owes,
    unpaid => m.owes,
    toGenerate => m.toGenerate,
    offRule => m.asked != m.amount,
  };
}

/// A scout year's dues, for the unit staff: their amounts, then what each member of the unit owes,
/// by family, beside the dues already generated; a search by name or totem keeps the families of
/// those it finds, whom it highlights, and the members are shown by whether they have paid, or
/// owe another amount than the rule's. Its
/// treasurers change the amounts, for all or for one member, generate the dues of the
/// members checked, at first all those still without one, send the e-mails that ask for
/// them and their reminders, to many at once or to one member, and record what is paid.
class DuesScreen extends StatefulWidget {
  const DuesScreen({super.key});

  @override
  State<DuesScreen> createState() => _DuesScreenState();
}

class _DuesScreenState extends State<DuesScreen> with ReloadsWhenBack {
  ({List<ScoutYear> years, bool unitStaff, bool linked})? _module;
  int? _yearId;
  YearDues? _dues;
  Object? _error;

  /// Among the members still without dues, those the treasurer unchecked.
  final _unchecked = <int>{};
  final _search = TextEditingController();
  var _shown = _Shown.all;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void reload() => _load();

  Future<void> _load() async {
    final app = context.readApp;
    final asked = _yearId;
    try {
      final module = await app.duesYears();
      final yearId = module.years.any((y) => y.id == asked)
          ? asked
          : module.years.where((y) => y.current).firstOrNull?.id;
      final dues = module.unitStaff && yearId != null
          ? await app.dues(yearId)
          : null;
      // Another year may have been turned to meanwhile.
      if (!mounted || asked != _yearId) return;
      setState(() {
        _module = module;
        _yearId = yearId;
        _dues = dues;
        _error = null;
      });
    } catch (e) {
      if (mounted && asked == _yearId) setState(() => _error = e);
    }
  }

  Future<void> _choose(ScoutYear year) async {
    setState(() {
      _yearId = year.id;
      _dues = null;
      _unchecked.clear();
    });
    await _load();
  }

  Future<void> _editRates(YearDues dues) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => RatesDialog(year: dues.year, rates: dues.rates),
    );
    if (saved == true) await _load();
  }

  Future<void> _editAmount(YearDues dues, DuesMember m) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => AmountDialog(year: dues.year, member: m),
    );
    if (saved == true) await _load();
  }

  Future<void> _generate(YearDues dues, List<DuesMember> members) async {
    final generated = await showDialog<bool>(
      context: context,
      builder: (_) => GenerateDialog(dues: dues, members: members),
    );
    if (generated == true) _unchecked.clear();
    // An activity may have been added, even when no dues were generated.
    await _load();
  }

  Future<void> _pay(YearDues dues, DuesMember m) async {
    await showDialog<void>(
      context: context,
      builder: (_) => PaymentDialog(
        year: dues.year,
        member: m,
        solidarity: dues.rates.solidarity,
      ),
    );
    // Its dues may have been recorded before an error kept the rest from being so.
    if (mounted) await _load();
  }

  Future<void> _sendEmails(
    YearDues dues,
    DuesEmailKind kind,
    List<DuesMember> members,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (_) =>
          SendDuesDialog(kind: kind, year: dues.year, members: members),
    );
    // Some may have been sent before it was closed.
    if (mounted) await _load();
  }

  Future<void> _sendNextEmail(YearDues dues, DuesMember m) async {
    await sendNextDuesEmail(context, dues.year, m);
    // Even unsent: it may have left before the connection was lost.
    if (mounted) await _load();
  }

  Future<void> _editTemplate(DuesEmailKind kind) async {
    final app = context.readApp;
    final reader = await showDialog<DuesReader>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Texte à modifier'),
        children: [
          for (final (reader, label) in const [
            (DuesReader.parents, 'Aux parents d’un animé'),
            (
              DuesReader.themself,
              'Aux animateurs, à la Route et au staff d’unité',
            ),
          ])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, reader),
              child: Text(label),
            ),
        ],
      ),
    );
    if (reader == null || !mounted) return;
    await editEmailTemplate(
      context,
      title: switch (kind) {
        DuesEmailKind.first => 'Texte de l’e-mail',
        DuesEmailKind.reminder => 'Texte du rappel',
      },
      load: () => app.duesTemplate(kind, reader),
      save: (text) => app.setDuesTemplate(kind, reader, text),
      note: '{QR cotisation} doit rester dans le message.',
      fields: [
        (
          'salutation',
          switch (reader) {
            DuesReader.parents => '« Chers parents »',
            DuesReader.themself => '« Bonjour » et le prénom du membre',
          },
        ),
        ('prénom', 'le prénom du membre'),
        ('nom', 'son nom'),
        ('section', 'sa section'),
        ('année', 'l’année scoute'),
        ('montant', 'le montant non payé de sa cotisation'),
        ('communication', 'la communication du virement'),
        ('QR cotisation', 'le QR code de paiement de la cotisation'),
        ('montant solidaire', 'le montant solidaire de l’année'),
        ('communication solidaire', 'la communication de son virement'),
        ('QR solidaire', 'le QR code du montant solidaire'),
        ('compte', 'l’IBAN du compte par défaut du staff d’unité'),
        ('titulaire', 'le titulaire de ce compte'),
        ('comptable', 'ton nom'),
      ],
    );
  }

  Widget _emails(YearDues dues) {
    final owing = [
      for (final f in dues.families)
        for (final m in f.members)
          if (m.owes) m,
    ];
    final waiting = owing.where((m) => m.emailedAt == null).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading('E-mails'),
        Text(
          !dues.mail
              ? 'Ce serveur n’envoie pas d’e-mails.'
              : owing.isEmpty
              ? 'Pas de cotisation générée non payée : l’e-mail de paiement part une fois la cotisation générée.'
              : '${owing.length == 1 ? 'Une cotisation générée est' : '${owing.length} cotisations générées sont'} non payée${owing.length == 1 ? '' : 's'} ; ${switch (waiting) {
                  0 => 'chaque membre concerné a reçu son e-mail.',
                  1 => 'un membre n’a pas encore reçu son e-mail.',
                  _ => '$waiting membres n’ont pas encore reçu leur e-mail.',
                }}',
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            FilledButton.icon(
              icon: const AppIcon(AppIcons.paperPlaneTilt),
              label: const Text('Envoyer les e-mails'),
              onPressed: !dues.mail || owing.isEmpty
                  ? null
                  : () => _sendEmails(dues, DuesEmailKind.first, owing),
            ),
            TextButton.icon(
              icon: const AppIcon(AppIcons.pencilSimple),
              label: const Text('Modifier le texte'),
              onPressed: () => _editTemplate(DuesEmailKind.first),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              icon: const AppIcon(AppIcons.clockClockwise),
              label: const Text('Envoyer un rappel'),
              onPressed: !dues.mail || owing.isEmpty
                  ? null
                  : () => _sendEmails(dues, DuesEmailKind.reminder, owing),
            ),
            TextButton.icon(
              icon: const AppIcon(AppIcons.pencilSimple),
              label: const Text('Modifier le rappel'),
              onPressed: () => _editTemplate(DuesEmailKind.reminder),
            ),
          ],
        ),
      ],
    );
  }

  Widget _heading(String text) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 4),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.secondary,
        ),
      ),
    );
  }

  Widget _rates(YearDues dues) {
    final theme = Theme.of(context);
    final (:one, :two, :three, :leader, :route, :solidarity) = dues.rates;
    Widget rate(String label, int cents) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Text(euros(cents), style: theme.textTheme.titleSmall),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading('Montants'),
        rate('Un animé dans l’unité', one),
        rate('Deux animés dans l’unité, chacun', two),
        rate('Trois animés et plus, chacun', three),
        rate('Un animateur', leader),
        rate('Un membre de la Route', route),
        rate('Montant solidaire proposé', solidarity),
        if (dues.ratesFrom != dues.year.startYear)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(switch (dues.ratesFrom) {
              null =>
                'Les montants de l’unité : aucun n’est encore enregistré pour ${dues.year.label}.',
              final from =>
                'Ceux de ${scoutYearLabel(from)} : aucun n’est encore enregistré pour ${dues.year.label}.',
            }, style: theme.textTheme.bodySmall),
          ),
        if (dues.canEdit)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const AppIcon(AppIcons.pencilSimple),
              label: const Text('Modifier les montants'),
              onPressed: () => _editRates(dues),
            ),
          ),
      ],
    );
  }

  String _status(DuesMember m) {
    return [
      m.toGenerate
          ? 'Pas encore générée'
          : m.dues.isEmpty
          ? 'Aucune cotisation due'
          : m.owes
          ? 'Générée, pas encore payée'
          : 'Payée le ${frDate(m.dues.last.repaidOn!)}',
      if (m.asked != m.amount) 'montant d’après la règle : ${euros(m.amount)}',
      if (m.emailedAt case final at?) 'e-mail envoyé le ${frDate(at)}',
      if (m.remindedAt case final at?) 'rappel envoyé le ${frDate(at)}',
      if (m.solidarity.isNotEmpty)
        'solidarité : ${euros(m.solidarity.fold(0, (sum, p) => sum + p.amount))}',
    ].join(' · ');
  }

  Widget _member(YearDues dues, DuesMember m, {required bool found}) {
    final theme = Theme.of(context);
    final pending = m.dues.isEmpty;
    final standing = pending
        ? null
        : m.owes
        ? theme.colorScheme.error
        : theme.colorScheme.secondary;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      selected: found,
      selectedTileColor: theme.colorScheme.secondaryContainer,
      leading: pending && dues.canEdit
          ? Checkbox(
              value: m.toGenerate && !_unchecked.contains(m.id),
              onChanged: m.toGenerate
                  ? (on) => setState(
                      () =>
                          on! ? _unchecked.remove(m.id) : _unchecked.add(m.id),
                    )
                  : null,
            )
          : pending
          ? const AppIcon(AppIcons.user)
          : m.owes
          ? const AppIcon(AppIcons.handCoins)
          : Icon(LineIcons.check, color: standing),
      onTap: pending || !dues.canEdit ? null : () => _pay(dues, m),
      title: NameWithTotem(m.name, totemShown(m.totem, m.cubTotem)),
      subtitle: Text.rich(
        TextSpan(
          text:
              '${{m.leader
                  ? 'Animateur'
                  : m.route
                  ? 'Route'
                  : 'Animé', ...m.sections}.join(' · ')}\n',
          children: [
            TextSpan(
              text: _status(m),
              style: TextStyle(color: standing),
            ),
          ],
        ),
      ),
      isThreeLine: true,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(euros(m.asked), style: theme.textTheme.titleSmall),
          if (dues.canEdit && m.owes)
            IconButton(
              tooltip: m.emailTo.isEmpty
                  ? 'Aucune adresse e-mail dans Desk pour ${m.name}'
                  : switch (m.nextEmail) {
                      DuesEmailKind.first => 'Envoyer l’e-mail pour ${m.name}',
                      DuesEmailKind.reminder =>
                        'Envoyer un rappel pour ${m.name}',
                    },
              icon: AppIcon(switch (m.nextEmail) {
                DuesEmailKind.first => AppIcons.paperPlaneTilt,
                DuesEmailKind.reminder => AppIcons.clockClockwise,
              }),
              onPressed: !dues.mail || m.emailTo.isEmpty
                  ? null
                  : () => _sendNextEmail(dues, m),
            ),
          if (dues.canEdit && (pending || m.owes))
            IconButton(
              tooltip: 'Modifier le montant de ${m.name}',
              icon: const AppIcon(AppIcons.pencilSimple),
              onPressed: () => _editAmount(dues, m),
            ),
        ],
      ),
    );
  }

  /// [found] the ids of its members the search found, none when nothing is searched.
  Widget _family(YearDues dues, DuesFamily f, Set<int> found) {
    final theme = Theme.of(context);
    final (:one, :two, :three, leader: _, route: _, solidarity: _) = dues.rates;
    return Card.outlined(
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (f.key != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Famille ${f.name}',
                      style: theme.textTheme.titleMedium,
                    ),
                    Text(switch (f.animes) {
                      0 => 'Aucun animé dans l’unité',
                      1 => 'Un animé dans l’unité : ${euros(one)}',
                      2 => 'Deux animés dans l’unité : ${euros(two)} chacun',
                      final n =>
                        '$n animés dans l’unité : ${euros(three)} chacun',
                    }, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
            for (final m in f.members)
              if (_shown.shows(m))
                _member(dues, m, found: found.contains(m.id)),
          ],
        ),
      ),
    );
  }

  List<Widget> _preview(YearDues dues) {
    final theme = Theme.of(context);
    final members = [for (final f in dues.families) ...f.members];
    final pending = [
      for (final m in members)
        if (m.toGenerate) m,
    ];
    final chosen = [
      for (final m in pending)
        if (!_unchecked.contains(m.id)) m,
    ];
    final generated = members.fold(0, (sum, m) => sum + m.generated);
    final owed = members.fold(0, (sum, m) => sum + m.owed);
    final found = {
      for (final m in members)
        if (_shown.shows(m) &&
            matches(
              [m.name, m.totem, m.cubTotem].whereType<String>().join(' '),
              _search.text,
            ))
          m.id,
    };
    final shown = [
      for (final f in dues.families)
        if (f.members.any((m) => found.contains(m.id))) f,
    ];
    final searching = _search.text.trim().isNotEmpty;
    return [
      _heading('Aperçu'),
      if (members.isEmpty)
        Text(
          'Aucun membre en ${dues.year.label} : l’import Desk de cette année les ajoute, dans le module Membres.',
        )
      else ...[
        Figures([
          (label: 'Déjà générées', cents: generated, negativeShown: false),
          (
            label: 'À générer',
            cents: pending.fold(0, (sum, m) => sum + m.asked),
            negativeShown: false,
          ),
        ]),
        const SizedBox(height: 8),
        Text(
          pending.isEmpty
              ? 'Toutes les cotisations de ${dues.year.label} sont générées.'
              : '${pending.length == 1 ? 'Un membre n’a' : '${pending.length} membres n’ont'} pas encore de cotisation pour ${dues.year.label}.',
        ),
        if (dues.canEdit && pending.isNotEmpty) ...[
          Text(
            'Chaque membre coché reçoit une recette de ${dues.books!.name} du montant de sa cotisation, qu’il doit jusqu’à ce qu’il la paie. Une cotisation supprimée dans la Compta est à générer à nouveau.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              icon: const Icon(LineIcons.check),
              label: Text(
                'Générer ${duesText(chosen.length)} · ${euros(chosen.fold(0, (sum, m) => sum + m.asked))}',
              ),
              onPressed: chosen.isEmpty ? null : () => _generate(dues, chosen),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                onPressed: chosen.isEmpty
                    ? null
                    : () => setState(
                        () => _unchecked.addAll(pending.map((m) => m.id)),
                      ),
                child: const Text('Tout décocher'),
              ),
              TextButton(
                onPressed: chosen.length == pending.length
                    ? null
                    : () => setState(_unchecked.clear),
                child: const Text('Tout cocher'),
              ),
            ],
          ),
        ],
        _heading('Paiements'),
        Figures([
          (label: 'Payées', cents: generated - owed, negativeShown: false),
          (label: 'Non payées', cents: owed, negativeShown: false),
          (
            label: 'Solidarité reçue',
            cents: dues.solidarityPaid,
            negativeShown: false,
          ),
        ]),
        if (dues.canEdit) ...[
          const SizedBox(height: 4),
          Text(
            'Touche un membre dont la cotisation est générée pour noter son paiement ou un montant solidaire : la Compta le note aussi.',
            style: theme.textTheme.bodySmall,
          ),
          _emails(dues),
        ],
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
                label: Text('${s.label} (${members.where(s.shows).length})'),
                selected: s == _shown,
                onSelected: (_) => setState(() => _shown = s),
              ),
          ],
        ),
        if (shown.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 16),
            child: Text('Aucun membre ne correspond.'),
          ),
        for (final f in shown) _family(dues, f, searching ? found : const {}),
      ],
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
    final dues = _dues;
    return RefreshIndicator(
      onRefresh: _load,
      child: PageBody(
        children: [
          if (!module.unitStaff && !module.linked) ...[
            const Text(
              'Ton compte n’est relié à aucun membre de l’unité, les Cotisations ne savent donc pas encore si tu es du staff d’unité. Un administrateur le relie à ta fiche dans le mode admin, onglet « Utilisateurs ».',
            ),
            if (context.app.user!.isAdmin) ...[
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  icon: const AppIcon(AppIcons.link),
                  label: const Text('Relier mon compte à un membre'),
                  onPressed: () => context.go('/admin/users'),
                ),
              ),
            ],
          ] else if (!module.unitStaff)
            const Text(
              'Les Cotisations sont ouvertes au staff d’unité ; ses comptables les génèrent.',
            )
          else if (module.years.isEmpty)
            const Text(
              'Aucune année scoute pour l’instant : un administrateur les ajoute dans Membres.',
            )
          else ...[
            YearBar(
              years: module.years,
              year: module.years.firstWhere((y) => y.id == _yearId),
              current: module.years.firstWhere((y) => y.current),
              label: (y) => y.label,
              onShow: _choose,
            ),
            if (dues == null)
              Padding(
                padding: const EdgeInsets.only(top: 24),
                child: _error == null
                    ? const Center(child: CircularProgressIndicator())
                    : Text(errorText(_error!)),
              )
            else ...[
              _rates(dues),
              ..._preview(dues),
            ],
          ],
        ],
      ),
    );
  }
}
