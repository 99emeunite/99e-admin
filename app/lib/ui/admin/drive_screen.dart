import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';
import 'drive_part.dart';

class DriveScreen extends StatefulWidget {
  const DriveScreen({super.key});

  @override
  State<DriveScreen> createState() => _DriveScreenState();
}

class _DriveScreenState extends State<DriveScreen> with ReloadsWhenBack {
  DriveLink? _drive;
  String? _clientId;
  String? _apiKey;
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
      final drive = await app.drive();
      final status = await app.authStatus();
      if (!mounted) return;
      setState(() {
        _drive = drive;
        _clientId = status.googleClientId;
        _apiKey = status.googleApiKey;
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
          DrivePart(
            drive: _drive,
            clientId: _clientId,
            apiKey: _apiKey,
            onChanged: (drive) => setState(() => _drive = drive),
          ),
        ],
      ),
    );
  }
}
