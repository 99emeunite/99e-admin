import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';
import '../year_bar.dart';
import 'camp_dialogs.dart';
import 'scheduled_camp.dart';

/// The camps the member organizes, every camp for the unit staff and the administrators, and those
/// they take part in, a scout year at a time: those under way and to come, then those over. Each
/// opens on its planning. Among those to come, the weekends and the camps of the schedule their
/// sections have yet to make a camp of: a tap makes it.
class CampsScreen extends StatefulWidget {
  const CampsScreen({super.key});

  @override
  State<CampsScreen> createState() => _CampsScreenState();
}

class _CampsScreenState extends State<CampsScreen> with ReloadsWhenBack {
  CampsPage? _page;
  int? _year;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void reload() => _load();

  Future<void> _load() async {
    final asked = _year;
    try {
      final page = await context.readApp.camps(asked);
      // Another year may have been turned to meanwhile.
      if (!mounted || asked != _year) return;
      setState(() {
        _page = page;
        _year = page.year;
        _error = null;
      });
    } catch (e) {
      if (mounted && asked == _year) setState(() => _error = e);
    }
  }

  Future<void> _choose(int year) async {
    setState(() {
      _year = year;
      _error = null;
    });
    await _load();
  }

  Future<void> _open(int id) async {
    await context.push('/camps/$id');
    if (mounted) await _load();
  }

  Future<void> _add(CampsPage page) async {
    final id = await showDialog<int>(
      context: context,
      builder: (_) => CampDialog(
        today: page.today,
        sections: page.sections,
        decides: page.decides,
      ),
    );
    if (id != null && mounted) await _open(id);
  }

  Future<void> _prepare(CampsPage page, PlannedCamp p) async {
    final id = await scheduledCampId(
      context,
      activityId: p.activityId,
      toPlan: [
        for (final s in page.sections)
          if (p.sectionIds.contains(s.id)) (id: s.id, name: s.name),
      ],
    );
    if (id != null && mounted) await _open(id);
  }

  /// [note]: what tells this camp from the others, if anything.
  Widget _card({
    required String name,
    required String when,
    required String sections,
    String? note,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    return Card.outlined(
      margin: const EdgeInsets.only(top: 8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              const AppIcon(AppIcons.tent, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: theme.textTheme.titleMedium),
                    Text(when, style: theme.textTheme.bodySmall),
                    Text(sections, style: theme.textTheme.bodySmall),
                    if (note != null)
                      Text(
                        note,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.secondary,
                        ),
                      ),
                  ],
                ),
              ),
              const Icon(LineIcons.caretRight),
            ],
          ),
        ),
      ),
    );
  }

  Widget _campCard(CampsPage page, Camp c) => _card(
    name: c.name,
    when: [campPeriod(c), ?c.place].join(' · '),
    sections: campSections(c, page.sections),
    note: c.organizes ? null : 'Tu participes',
    onTap: () => _open(c.id),
  );

  Widget _plannedCard(CampsPage page, PlannedCamp p) => _card(
    name: p.title,
    when: campDays(p.fromDay, p.toDay),
    sections: [
      for (final s in page.sections)
        if (p.sectionIds.contains(s.id)) s.name,
    ].join(', '),
    note: 'Dans le Calendrier, pas encore préparé',
    onTap: () => _prepare(page, p),
  );

  @override
  Widget build(BuildContext context) {
    final page = _page;
    if (page == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : PageBody(children: [Text(errorText(_error!))]);
    }
    // A year whose last camp was just deleted is still the one shown.
    final years = {...page.years, _year!}.toList()
      ..sort((a, b) => b.compareTo(a));
    if (!page.reads && page.camps.isEmpty && years.length == 1) {
      return PageBody(
        children: [
          Text(
            page.linked
                ? 'Les camps auxquels tu participes s’afficheront ici, une fois que leurs organisateurs t’y auront ajouté.'
                : 'Ton compte n’est relié à aucun membre de l’unité, le module Camps ne sait donc pas encore quels camps sont les tiens. Un administrateur le relie à ta fiche dans le mode admin, onglet « Utilisateurs ».',
          ),
        ],
      );
    }
    final theme = Theme.of(context);
    final year = scoutYearLabel(page.year);
    // The server gives each list by first day: what is planned goes before a camp of a later one.
    final planned = [...page.planned];
    final toCome = <Widget>[];
    for (final c in page.camps) {
      if (c.toDay.isBefore(page.today)) continue;
      while (planned.isNotEmpty && planned.first.fromDay.isBefore(c.fromDay)) {
        toCome.add(_plannedCard(page, planned.removeAt(0)));
      }
      toCome.add(_campCard(page, c));
    }
    toCome.addAll([for (final p in planned) _plannedCard(page, p)]);
    final over = [
      for (final c in page.camps.reversed)
        if (c.toDay.isBefore(page.today)) c,
    ];
    return RefreshIndicator(
      onRefresh: _load,
      child: PageBody(
        children: [
          if (years.length > 1) ...[
            YearBar(
              years: years,
              year: _year!,
              current: scoutYearOf(page.today),
              label: scoutYearLabel,
              onShow: _choose,
            ),
            const SizedBox(height: 16),
          ],
          if (page.reads) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                icon: const Icon(LineIcons.plus),
                label: const Text('Nouveau camp'),
                onPressed: () => _add(page),
              ),
            ),
            const SizedBox(height: 16),
          ],
          if (page.year != _year)
            _error == null
                ? const Center(child: CircularProgressIndicator())
                : Text(errorText(_error!))
          else ...[
            if (page.camps.isEmpty && page.planned.isEmpty)
              Text(
                page.decides
                    ? 'Aucun camp en $year pour l’instant.'
                    : page.reads
                    ? 'Aucun camp pour tes sections en $year pour l’instant.'
                    : 'Tu ne participes à aucun camp en $year pour l’instant.',
              ),
            ...toCome,
            if (over.isNotEmpty) ...[
              SizedBox(height: toCome.isEmpty ? 0 : 24),
              Text('Camps passés', style: theme.textTheme.titleLarge),
              for (final c in over) _campCard(page, c),
            ],
          ],
        ],
      ),
    );
  }
}
