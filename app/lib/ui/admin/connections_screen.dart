import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';
import 'calendar_part.dart';
import 'drive_part.dart';
import 'mail_part.dart';
import 'meetings_part.dart';

enum _State { working, off, failing }

/// What the server is connected to: the Google Calendar of the rooms, the one the unit's meetings
/// are read from, the Google Drive and the SMTP server; each said working or not at the top.
class ConnectionsScreen extends StatefulWidget {
  const ConnectionsScreen({super.key});

  @override
  State<ConnectionsScreen> createState() => _ConnectionsScreenState();
}

class _ConnectionsScreenState extends State<ConnectionsScreen>
    with ReloadsWhenBack {
  CalendarLink? _calendar;
  MeetingsLink? _meetings;
  DriveLink? _drive;
  ({MailSetup? setup, List<SentEmail> emails})? _mail;

  /// The server's Google client, null where this app cannot link an account through it.
  String? _clientId;

  /// The server's browser key, which Google's folder picker needs; null where it has none.
  String? _apiKey;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void reload() => _load();

  Future<void> _load() async {
    final app = context.readApp;
    try {
      final calendar = await app.calendarLink();
      final meetings = await app.meetingsLink();
      final drive = await app.drive();
      final mail = await app.mail();
      final status = await app.authStatus();
      if (!mounted) return;
      setState(() {
        _calendar = calendar;
        _meetings = meetings;
        _drive = drive;
        _mail = mail;
        _clientId = status.googleClientId;
        _apiKey = status.googleApiKey;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _loadMail() async {
    try {
      final mail = await context.readApp.mail();
      if (mounted) setState(() => _mail = mail);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Widget _line(String name, _State state, String text) {
    final scheme = Theme.of(context).colorScheme;
    final (icon, color) = switch (state) {
      _State.working => (LineIcons.check, scheme.primary),
      _State.off => (LineIcons.minus, scheme.onSurfaceVariant),
      _State.failing => (LineIcons.x, scheme.error),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '$name : $text',
              style: state == _State.failing ? TextStyle(color: color) : null,
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _states(({MailSetup? setup, List<SentEmail> emails}) mail) {
    const refused = 'Google refuse l’accès';
    return [
      switch (_calendar) {
        null => _line(calendarTitle, _State.off, 'non relié'),
        CalendarLink(accessLost: true) => _line(
          calendarTitle,
          _State.failing,
          refused,
        ),
        CalendarLink(calendarId: null) => _line(
          calendarTitle,
          _State.failing,
          'aucun calendrier choisi',
        ),
        CalendarLink(due: 0, :final email) => _line(
          calendarTitle,
          _State.working,
          'relié à $email',
        ),
        CalendarLink(due: 1) => _line(
          calendarTitle,
          _State.failing,
          '1 changement en attente',
        ),
        CalendarLink(:final due) => _line(
          calendarTitle,
          _State.failing,
          '$due changements en attente',
        ),
      },
      switch (_meetings) {
        null => _line(meetingsTitle, _State.off, 'non relié'),
        MeetingsLink(accessLost: true) => _line(
          meetingsTitle,
          _State.failing,
          refused,
        ),
        MeetingsLink(calendarId: null) => _line(
          meetingsTitle,
          _State.failing,
          'aucun calendrier choisi',
        ),
        MeetingsLink(writes: false) => _line(
          meetingsTitle,
          _State.failing,
          'à relier à nouveau, pour recevoir le calendrier',
        ),
        MeetingsLink(due: 0, :final email) => _line(
          meetingsTitle,
          _State.working,
          'relié à $email',
        ),
        MeetingsLink(due: 1) => _line(
          meetingsTitle,
          _State.failing,
          '1 changement en attente',
        ),
        MeetingsLink(:final due) => _line(
          meetingsTitle,
          _State.failing,
          '$due changements en attente',
        ),
      },
      switch (_drive) {
        null => _line(driveTitle, _State.off, 'non relié'),
        DriveLink(accessLost: true) => _line(
          driveTitle,
          _State.failing,
          refused,
        ),
        final drive when backupLate(drive) => _line(
          driveTitle,
          _State.failing,
          'la sauvegarde ne se fait plus',
        ),
        DriveLink(:final email) => _line(
          driveTitle,
          _State.working,
          'relié à $email',
        ),
      },
      switch (mail) {
        (setup: null, emails: _) => _line(
          mailTitle,
          _State.off,
          'aucun serveur d’envoi',
        ),
        (setup: _, emails: [SentEmail(error: _?), ...]) => _line(
          mailTitle,
          _State.failing,
          'le dernier n’est pas parti',
        ),
        (:final setup?, emails: _) => _line(
          mailTitle,
          _State.working,
          'envoyés par ${setup.host}',
        ),
      },
    ];
  }

  @override
  Widget build(BuildContext context) {
    final mail = _mail;
    if (mail == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : PageBody(children: [Text(errorText(_error!))]);
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: PageBody(
        children: [
          ..._states(mail),
          const Divider(height: 48),
          CalendarPart(
            link: _calendar,
            clientId: _clientId,
            onChanged: (link) => setState(() => _calendar = link),
          ),
          const Divider(height: 48),
          MeetingsPart(
            link: _meetings,
            clientId: _clientId,
            onChanged: (link) => setState(() => _meetings = link),
          ),
          const Divider(height: 48),
          DrivePart(
            drive: _drive,
            clientId: _clientId,
            apiKey: _apiKey,
            onChanged: (drive) => setState(() => _drive = drive),
          ),
          const Divider(height: 48),
          MailPart(setup: mail.setup, emails: mail.emails, onSent: _loadMail),
        ],
      ),
    );
  }
}
