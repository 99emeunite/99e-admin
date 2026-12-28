import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';
import 'mail_part.dart';

class MailScreen extends StatefulWidget {
  const MailScreen({super.key});

  @override
  State<MailScreen> createState() => _MailScreenState();
}

class _MailScreenState extends State<MailScreen> with ReloadsWhenBack {
  ({MailSetup? setup, List<SentEmail> emails})? _mail;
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
      final mail = await context.readApp.mail();
      if (!mounted) return;
      setState(() {
        _mail = mail;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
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
          MailPart(setup: mail.setup, emails: mail.emails, onSent: _load),
        ],
      ),
    );
  }
}
