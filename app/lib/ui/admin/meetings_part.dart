import 'package:material_ui/material_ui.dart';

import '../../core/app_info.dart';
import '../../core/models.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../scope.dart';

const meetingsTitle = 'Agenda des réunions';

/// The Google Calendar of the unit's meetings: an administrator links an account, then chooses one
/// of its calendars, which the app reads and writes the schedule in, and may choose another for the
/// drafts of the schedule.
class MeetingsPart extends StatefulWidget {
  const MeetingsPart({
    super.key,
    required this.link,
    required this.clientId,
    required this.onChanged,
  });

  final MeetingsLink? link;

  /// The server's Google client, null where this app cannot link an account through it.
  final String? clientId;
  final ValueChanged<MeetingsLink?> onChanged;

  @override
  State<MeetingsPart> createState() => _MeetingsPartState();
}

class _MeetingsPartState extends State<MeetingsPart> {
  var _busy = false;

  Future<void> _run(Future<void> Function() change) async {
    setState(() => _busy = true);
    try {
      await change();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _link() async {
    final link = await context.readApp.linkMeetings(widget.clientId!);
    if (link == null || !mounted) return;
    widget.onChanged(link);
    if (link.calendarId == null) await _choose();
  }

  Future<void> _choose() async {
    final app = context.readApp;
    final calendars = await app.meetingsCalendars();
    if (!mounted) return;
    final id = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Quel calendrier contient les réunions ?'),
        children: [
          if (widget.link?.calendarId != null)
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                'Si tu en changes, les activités venues de l’ancien quittent le module Calendrier et y restent dans Google Agenda ; celles planifiées dans l’application vont dans le nouveau.',
              ),
            ),
          for (final c in calendars)
            if (c.id != widget.link?.draftCalendarId)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, c.id),
                child: Text(c.name),
              ),
        ],
      ),
    );
    if (id == null) return;
    final link = await app.chooseMeetingsCalendar(id);
    if (mounted) widget.onChanged(link);
  }

  Future<void> _chooseDraft() async {
    final app = context.readApp;
    final calendars = await app.meetingsCalendars();
    if (!mounted) return;
    final chosen = await showDialog<({String? id})>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Quel calendrier contient le brouillon ?'),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(
              'Ce que le staff d’unité planifie pour une année scoute suivante y reste, sans que les autres membres le voient, jusqu’à ce qu’il publie cette année : tout passe alors dans l’agenda des réunions.',
            ),
          ),
          for (final c in calendars)
            if (c.id != widget.link?.calendarId)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, (id: c.id)),
                child: Text(c.name),
              ),
          if (widget.link?.draftCalendarId != null)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, (id: null)),
              child: const Text('Aucun : ne plus tenir de brouillon'),
            ),
        ],
      ),
    );
    if (chosen == null) return;
    final link = await app.chooseDraftCalendar(chosen.id);
    if (mounted) widget.onChanged(link);
  }

  Future<void> _send() async {
    final link = await context.readApp.sendToMeetings();
    if (mounted) widget.onChanged(link);
  }

  Future<void> _unlink() async {
    if (!await confirm(
      context,
      title: 'Délier les réunions de ${widget.link!.email} ?',
      message:
          'Les réunions n’apparaîtront plus dans les Tâches et les Locaux, et Google Agenda ne suivra plus le Calendrier. Rien n’y est supprimé.',
      action: 'Délier',
    )) {
      return;
    }
    if (!mounted) return;
    await context.readApp.unlinkMeetings();
    if (mounted) widget.onChanged(null);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final link = widget.link;
    final canLink =
        widget.clientId != null &&
        (context.readApp.googleAuth?.givesServerCode ?? false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(meetingsTitle, style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(
          'Les réunions d’un calendrier Google de l’unité s’affichent dans le calendrier des tâches des locaux, que lisent les animateurs et le staff d’unité, et dans celui des jours d’une tâche à planifier. Le module Calendrier et lui restent synchronisés dans les deux sens : ce qui est ajouté, modifié ou supprimé d’un côté l’est aussi de l’autre.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        if (link == null)
          const Text('Aucun calendrier des réunions n’est relié.')
        else
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const AppIcon(AppIcons.calendarDots),
            title: Text(link.calendarName ?? 'Aucun calendrier choisi'),
            subtitle: Text('Agenda de ${link.email}'),
            trailing: IconButton(
              tooltip: 'Délier les réunions',
              icon: const AppIcon(AppIcons.linkBreak),
              onPressed: _busy ? null : () => _run(_unlink),
            ),
          ),
        if (link?.draftCalendarName case final draft?)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const AppIcon(AppIcons.calendarDots),
            title: Text(draft),
            subtitle: const Text(
              'Agenda brouillon, pour les années scoutes suivantes',
            ),
          ),
        if (link != null && link.accessLost)
          Text(accessLostText, style: TextStyle(color: theme.colorScheme.error))
        else if (link != null && !link.writes)
          Text(
            'Ce compte a été relié quand $appName ne faisait que lire l’agenda : relie-le à nouveau pour que le Calendrier s’y affiche.',
            style: TextStyle(color: theme.colorScheme.error),
          )
        else if (link != null && link.calendarId != null && link.due > 0) ...[
          Text(
            link.due == 1
                ? '1 changement du Calendrier n’est pas encore dans l’agenda.'
                : '${link.due} changements du Calendrier ne sont pas encore dans l’agenda.',
            style: TextStyle(color: theme.colorScheme.error),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: _busy ? null : () => _run(_send),
              icon: const Icon(LineIcons.arrowsClockwise),
              label: const Text('Envoyer maintenant'),
            ),
          ),
        ],
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (link != null)
              FilledButton(
                onPressed: _busy ? null : () => _run(_choose),
                child: Text(
                  link.calendarId == null
                      ? 'Choisir le calendrier'
                      : 'Changer de calendrier',
                ),
              ),
            if (link != null && link.calendarId != null)
              OutlinedButton(
                onPressed: _busy ? null : () => _run(_chooseDraft),
                child: Text(
                  link.draftCalendarId == null
                      ? 'Choisir l’agenda brouillon'
                      : 'Changer d’agenda brouillon',
                ),
              ),
            if (canLink)
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _run(_link),
                icon: const AppIcon(AppIcons.link),
                label: Text(
                  link == null
                      ? 'Relier l’agenda des réunions'
                      : 'Relier un autre compte pour les réunions',
                ),
              ),
          ],
        ),
      ],
    );
  }
}
