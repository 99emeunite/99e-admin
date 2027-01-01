import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';
import 'camp_dialogs.dart';
import 'camp_meal.dart';
import 'camp_timetable.dart';

enum _DayTypeAction { rename, delete }

/// A day type of a camp: its timetable, to copy onto the days of the camp chosen.
class DayTypeScreen extends StatefulWidget {
  const DayTypeScreen({
    super.key,
    required this.campId,
    required this.dayTypeId,
  });

  final int campId;
  final int dayTypeId;

  @override
  State<DayTypeScreen> createState() => _DayTypeScreenState();
}

class _DayTypeScreenState extends State<DayTypeScreen> with ReloadsWhenBack {
  CampPlanning? _planning;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void reload() => _load();

  Future<void> _load() async {
    try {
      final planning = await context.readApp.camp(widget.campId);
      if (!mounted) return;
      setState(() {
        _planning = planning;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Opens [form], which pops true once it saved something.
  Future<void> _open(Widget form) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => form,
    );
    if (saved == true && mounted) await _load();
  }

  Future<void> _act(_DayTypeAction action, CampDayType dayType) async {
    final app = context.readApp;
    switch (action) {
      case _DayTypeAction.rename:
        await _open(
          NameDialog(
            title: 'Renommer la journée type',
            name: dayType.name,
            maxLength: 60,
            save: (name) =>
                app.saveCampDayType(widget.campId, name, id: dayType.id),
          ),
        );
      case _DayTypeAction.delete:
        final sure = await confirm(
          context,
          title: 'Supprimer « ${dayType.name} » ?',
          message:
              'La journée type est supprimée avec son horaire ; les jours où elle a été appliquée gardent leurs activités.',
          action: 'Supprimer',
        );
        if (!sure || !mounted) return;
        try {
          await app.deleteCampDayType(widget.campId, dayType.id);
          if (mounted) context.pop();
        } catch (e) {
          if (mounted) showError(context, e);
        }
    }
  }

  List<Widget> _body(CampPlanning p, CampDayType dayType) {
    final empty = !p.activities.any((a) => a.dayTypeId == dayType.id);
    return [
      Text(
        'Journée type de « ${p.camp.name} » : son horaire s’applique aux jours du camp que tu choisis, et chaque jour se modifie ensuite sans la changer.',
      ),
      const SizedBox(height: 8),
      if (empty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Text('Aucune activité pour l’instant.'),
        ),
      CampTimetable(
        planning: p,
        dayTypeId: dayType.id,
        onChanged: _load,
        actions: [
          OutlinedButton.icon(
            icon: const AppIcon(AppIcons.forkKnife),
            label: const Text('Ajouter un repas'),
            onPressed: () =>
                _open(CampMealDialog(campId: p.camp.id, dayTypeId: dayType.id)),
          ),
          OutlinedButton.icon(
            icon: const AppIcon(AppIcons.copy),
            label: const Text('Appliquer à des jours'),
            onPressed: empty
                ? null
                : () =>
                      _open(ApplyDayTypeDialog(planning: p, dayType: dayType)),
          ),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final p = _planning;
    final dayType = p?.dayTypes
        .where((t) => t.id == widget.dayTypeId)
        .firstOrNull;
    return Scaffold(
      appBar: PageBar(
        title: Text(dayType?.name ?? 'Journée type'),
        actions: [
          if (dayType != null)
            PopupMenuButton<_DayTypeAction>(
              icon: const Icon(LineIcons.dotsThreeVertical),
              tooltip: 'Actions pour la journée type',
              onSelected: (action) => _act(action, dayType),
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: _DayTypeAction.rename,
                  child: Text('Renommer'),
                ),
                PopupMenuItem(
                  value: _DayTypeAction.delete,
                  child: Text('Supprimer'),
                ),
              ],
            ),
        ],
      ),
      body: p == null
          ? _error == null
                ? const Center(child: CircularProgressIndicator())
                : PageBody(children: [Text(errorText(_error!))])
          : RefreshIndicator(
              onRefresh: _load,
              child: PageBody(
                children: dayType == null
                    ? const [Text('Cette journée type n’existe plus.')]
                    : _body(p, dayType),
              ),
            ),
    );
  }
}
