import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/models.dart';
import '../../core/search.dart';
import '../compta/balance_figures.dart';
import '../icons.dart';
import '../members/member_search.dart';
import '../members/section_screen.dart';
import '../messages.dart';
import '../scope.dart';
import '../shell.dart';
import 'dues_dialogs.dart';

/// A scout year's dues, for the unit staff: their amounts, then what each member of the unit owes,
/// by family, beside the dues already generated; a search by name or totem keeps the families of
/// those it finds, whom it highlights. Its treasurers change the amounts, and generate the dues of
/// the members checked, at first all those still without one.
class DuesScreen extends StatefulWidget {
  const DuesScreen({super.key});

  @override
  State<DuesScreen> createState() => _DuesScreenState();
}

class _DuesScreenState extends State<DuesScreen> {
  ({List<ScoutYear> years, bool unitStaff, bool linked})? _module;
  int? _yearId;
  YearDues? _dues;
  Object? _error;

  /// Among the members still without dues, those the treasurer unchecked.
  final _unchecked = <int>{};
  final _search = TextEditingController();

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

  Future<void> _load() async {
    final app = context.readApp;
    try {
      final module = await app.duesYears();
      final yearId = module.years.any((y) => y.id == _yearId)
          ? _yearId
          : module.years.where((y) => y.current).firstOrNull?.id;
      final dues = module.unitStaff && yearId != null
          ? await app.dues(yearId)
          : null;
      if (!mounted) return;
      setState(() {
        _module = module;
        _yearId = yearId;
        _dues = dues;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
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

  Future<void> _generate(YearDues dues, List<DuesMember> members) async {
    final generated = await showDialog<bool>(
      context: context,
      builder: (_) => GenerateDialog(dues: dues, members: members),
    );
    if (generated == true) _unchecked.clear();
    // An activity may have been added, even when no dues were generated.
    await _load();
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
    final (:one, :two, :three, :leader, :route) = dues.rates;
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
              icon: const DuoIcon(DuoIcons.pencilSimple),
              label: const Text('Modifier les montants'),
              onPressed: () => _editRates(dues),
            ),
          ),
      ],
    );
  }

  String _status(DuesMember m) {
    if (m.dues.isEmpty) return 'Pas encore générée';
    final paid = m.dues.every((d) => d.repaidOn != null);
    return [
      paid ? 'Payée' : 'Générée, pas encore payée',
      if (m.generated != m.amount)
        'montant d’après la règle : ${euros(m.amount)}',
    ].join(' · ');
  }

  Widget _member(YearDues dues, DuesMember m, {required bool found}) {
    final theme = Theme.of(context);
    final pending = m.dues.isEmpty;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      selected: found,
      selectedTileColor: theme.colorScheme.secondaryContainer,
      leading: pending && dues.canEdit
          ? Checkbox(
              value: !_unchecked.contains(m.id),
              onChanged: (on) => setState(
                () => on! ? _unchecked.remove(m.id) : _unchecked.add(m.id),
              ),
            )
          : DuoIcon(pending ? DuoIcons.user : DuoIcons.plusCircle),
      title: NameWithTotem(m.name, totemShown(m.totem, m.cubTotem)),
      subtitle: Text(
        '${{m.leader
            ? 'Animateur'
            : m.route
            ? 'Route'
            : 'Animé', ...m.sections}.join(' · ')}\n${_status(m)}',
      ),
      isThreeLine: true,
      trailing: Text(
        euros(pending ? m.amount : m.generated),
        style: theme.textTheme.titleSmall,
      ),
    );
  }

  /// [found] the ids of its members the search found, none when nothing is searched.
  Widget _family(YearDues dues, DuesFamily f, Set<int> found) {
    final theme = Theme.of(context);
    final (:one, :two, :three, leader: _, route: _) = dues.rates;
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
        if (m.dues.isEmpty) m,
    ];
    final chosen = [
      for (final m in pending)
        if (!_unchecked.contains(m.id)) m,
    ];
    final generated = members.fold(0, (sum, m) => sum + m.generated);
    final found = {
      for (final m in members)
        if (matches(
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
        const Text(
          'Aucun membre : l’import Desk les ajoute, dans le module Membres.',
        )
      else ...[
        Figures([
          (label: 'Déjà générées', cents: generated, negativeShown: false),
          (
            label: 'À générer',
            cents: pending.fold(0, (sum, m) => sum + m.amount),
            negativeShown: false,
          ),
        ]),
        const SizedBox(height: 8),
        Text(
          pending.isEmpty
              ? 'Chaque membre a sa cotisation de ${dues.year.label}.'
              : '${pending.length == 1 ? 'Un membre n’a' : '${pending.length} membres n’ont'} pas encore de cotisation pour ${dues.year.label}.',
        ),
        if (dues.canEdit && pending.isNotEmpty) ...[
          Text(
            'Chaque membre coché reçoit une recette de ${dues.books!.name} du montant de sa cotisation, qu’il doit jusqu’à ce qu’il la paie. Une cotisation supprimée dans la Compta est à générer à nouveau.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                icon: const Icon(LineIcons.check),
                label: Text(
                  'Générer ${duesText(chosen.length)} · ${euros(chosen.fold(0, (sum, m) => sum + m.amount))}',
                ),
                onPressed: chosen.isEmpty
                    ? null
                    : () => _generate(dues, chosen),
              ),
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
        const SizedBox(height: 16),
        MemberSearchField(_search, onChanged: () => setState(() {})),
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
              'Votre compte n’est relié à aucun membre de l’unité, les Cotisations ne savent donc pas encore si vous êtes du staff d’unité. Un administrateur le relie à votre fiche dans le mode admin, onglet « Utilisateurs ».',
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
              'Les Cotisations sont ouvertes au staff d’unité ; ses comptables les génèrent.',
            )
          else if (module.years.isEmpty)
            const Text(
              'Aucune année scoute pour l’instant : un administrateur les ajoute en mode admin.',
            )
          else ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final y in module.years)
                  ChoiceChip(
                    label: Text(y.label),
                    selected: y.id == _yearId,
                    onSelected: (_) => _choose(y),
                  ),
              ],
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
