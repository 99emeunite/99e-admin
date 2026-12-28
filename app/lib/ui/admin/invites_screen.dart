import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';
import 'invites_part.dart';

class InvitesScreen extends StatefulWidget {
  const InvitesScreen({super.key});

  @override
  State<InvitesScreen> createState() => _InvitesScreenState();
}

class _InvitesScreenState extends State<InvitesScreen> with ReloadsWhenBack {
  List<Invite>? _invites;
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
      final invites = await context.readApp.invites();
      if (!mounted) return;
      setState(() {
        _invites = invites;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final invites = _invites;
    if (invites == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : PageBody(children: [Text(errorText(_error!))]);
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: PageBody(
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              InviteButtons(onChanged: _load),
              const InviteEmailButton(),
            ],
          ),
          const SizedBox(height: 16),
          InvitesList(invites: invites, onChanged: _load),
        ],
      ),
    );
  }
}
