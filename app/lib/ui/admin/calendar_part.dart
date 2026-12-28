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

  Future<void> _unlink() async {
    if (!await confirm(
      context,
      title: 'Délier l’agenda de ${widget.link!.email} ?',
      message:
          'Le calendrier des locaux y reste, mais $appName ne le tiendra plus à jour. Relier un compte ensuite y crée un nouveau calendrier.',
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
          'Les réservations confirmées s’affichent dans un nouveau calendrier, à part des autres, que $appName crée dans le compte Google relié ici, et tient à jour. Partage-le depuis Google Agenda, dans ses paramètres. Ce qui y est ajouté à la main ne réserve pas le local.',
          style: small,
        ),
        const SizedBox(height: 16),
        if (link == null)
          const Text('Aucun Google Agenda n’est relié.')
        else ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const DuoIcon(DuoIcons.calendarCheck),
            title: Text(link.calendarName),
            subtitle: Text(
              'Agenda de ${link.email}, relié le ${frDate(link.linkedAt)}',
            ),
            trailing: IconButton(
              tooltip: 'Délier l’agenda des locaux',
              icon: const DuoIcon(DuoIcons.linkBreak),
              onPressed: _unlink,
            ),
          ),
          if (link.accessLost)
            Text(
              accessLostText,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          if (link.due > 0) ...[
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
              onPressed: _busy
                  ? null
                  : () => _withGoogle(() => app.linkCalendar(widget.clientId!)),
              icon: const DuoIcon(DuoIcons.link),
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
