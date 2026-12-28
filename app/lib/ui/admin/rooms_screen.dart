import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';
import 'calendar_part.dart';
import 'meetings_part.dart';

/// The Google Calendar that shows the rooms' bookings, and the one the unit's meetings are read from.
class AdminRoomsScreen extends StatefulWidget {
  const AdminRoomsScreen({super.key});

  @override
  State<AdminRoomsScreen> createState() => _AdminRoomsScreenState();
}

class _AdminRoomsScreenState extends State<AdminRoomsScreen>
    with ReloadsWhenBack {
  CalendarLink? _calendar;
  MeetingsLink? _meetings;

  /// The server's Google client, null where this app cannot link a calendar through it.
  String? _clientId;
  var _loaded = false;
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
      final status = await app.authStatus();
      if (!mounted) return;
      setState(() {
        _calendar = calendar;
        _meetings = meetings;
        _clientId = status.googleClientId;
        _loaded = true;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : PageBody(children: [Text(errorText(_error!))]);
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: PageBody(
        children: [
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
        ],
      ),
    );
  }
}
