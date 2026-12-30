import 'package:material_ui/material_ui.dart';

import '../../core/app_info.dart';
import '../../core/models.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../scope.dart';

const calendarTitle = 'Agenda des locaux';

/// The Google Calendar that shows the rooms' bookings and the tasks: an administrator links an
/// account, in which the app makes a calendar of its own.
class CalendarPart extends StatefulWidget {
  const CalendarPart({
    super.key,
    required this.link,
    required this.clientId,
    required this.onChanged,
  });

  final CalendarLink? link;

  /// The server's Google client, null where this app cannot link a calendar through it.
  final String? clientId;
  final ValueChanged<CalendarLink?> onChanged;

  @override
  State<CalendarPart> createState() => _CalendarPartState();
}

class _CalendarPartState extends State<CalendarPart> {
  var _busy = false;

  Future<void> _withGoogle(Future<CalendarLink?> Function() ask) async {
    setState(() => _busy = true);
    try {
      final link = await ask();
      if (mounted && link != null) widget.onChanged(link);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<CalendarLink?> _link() async {
    final link = await context.readApp.linkCalendar(widget.clientId!);
    if (link == null || link.calendarId != null || !mounted) return link;
    widget.onChanged(link);
    return _choose(link);
  }

  Future<CalendarLink?> _choose(CalendarLink link) async {
    final app = context.readApp;
    final found = await app.foundCalendars();
    if (!mounted) return null;
    final CalendarLink(:calendarName, :email) = link;
    final theme = Theme.of(context);
    final chosen = await showDialog<({String? id})>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(switch (found.length) {
          0 => 'Le calendrier « $calendarName » n’existe plus',
          1 => 'Un calendrier « $calendarName » existe déjà',
          final n => '$n calendriers « $calendarName » existent déjà',
        }),
        children: [
          if (found.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                'Dans l’agenda de $email. $appName peut continuer à en tenir un à jour, avec ses partages, ou en créer un nouveau.',
              ),
            ),
          for (final c in found)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, (id: c.id)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Utiliser ce calendrier'),
                  Text(switch (c.firstDay) {
                    null => 'Aucun événement',
                    final day => 'Premier événement le ${frDate(day)}',
                  }, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, (id: null)),
            child: const Text('Créer un nouveau calendrier'),
          ),
        ],
      ),
    );
    return chosen == null ? null : await app.chooseCalendar(chosen.id);
  }

  Future<void> _unlink() async {
    if (!await confirm(
      context,
      title: 'Délier l’agenda de ${widget.link!.email} ?',
      message:
          'Le calendrier des locaux y reste, mais $appName ne le tiendra plus à jour. Si tu relies ce compte ensuite, tu pourras le reprendre.',
      action: 'Délier',
    )) {
      return;
    }
    if (!mounted) return;
    try {
      await context.readApp.unlinkCalendar();
      if (mounted) widget.onChanged(null);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall;
    final app = context.readApp;
    final link = widget.link;
    final canLink =
        widget.clientId != null && (app.googleAuth?.givesServerCode ?? false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(calendarTitle, style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(
          'Les réservations confirmées s’affichent dans un calendrier à part des autres, que $appName crée dans le compte Google relié ici, et tient à jour. Partage-le depuis Google Agenda, dans ses paramètres. Ce qui y est ajouté à la main ne réserve pas le local.',
          style: small,
        ),
        const SizedBox(height: 16),
        if (link == null)
          const Text('Aucun Google Agenda n’est relié.')
        else ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const AppIcon(AppIcons.calendarCheck),
            title: Text(
              link.calendarId == null
                  ? 'Aucun calendrier choisi'
                  : link.calendarName,
            ),
            subtitle: Text(
              'Agenda de ${link.email}, relié le ${frDate(link.linkedAt)}',
            ),
            trailing: IconButton(
              tooltip: 'Délier l’agenda des locaux',
              icon: const AppIcon(AppIcons.linkBreak),
              onPressed: _unlink,
            ),
          ),
          if (link.accessLost)
            Text(
              accessLostText,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          if (link.calendarId == null)
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => _withGoogle(() => _choose(link)),
                child: const Text('Choisir le calendrier'),
              ),
            )
          else if (link.due > 0) ...[
            Text(
              link.due == 1
                  ? '1 changement n’est pas encore dans l’agenda.'
                  : '${link.due} changements ne sont pas encore dans l’agenda.',
              style: TextStyle(color: theme.colorScheme.error),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: _busy ? null : () => _withGoogle(app.sendToCalendar),
                icon: const Icon(LineIcons.arrowsClockwise),
                label: const Text('Envoyer maintenant'),
              ),
            ),
          ],
        ],
        const SizedBox(height: 16),
        if (canLink)
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: _busy ? null : () => _withGoogle(_link),
              icon: const AppIcon(AppIcons.link),
              label: Text(
                link == null
                    ? 'Relier un Google Agenda'
                    : 'Relier un autre compte',
              ),
            ),
          )
        else
          Text(
            app.googleAuth?.givesServerCode ?? false
                ? 'La connexion avec Google n’est pas configurée sur ce serveur : aucun agenda ne peut y être relié.'
                : 'Un Google Agenda se relie depuis l’application web.',
            style: small,
          ),
      ],
    );
  }
}
