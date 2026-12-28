import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import 'icons.dart';
import 'messages.dart';
import 'offline.dart';
import 'scope.dart';
import 'shell.dart';

const notificationsPath = '/notifications';

/// The way to the notifications, with how many are unread: asked for again each time the member
/// opens a page or comes back to the app.
class NotificationsButton extends StatefulWidget {
  const NotificationsButton({super.key, required this.location});

  final String location;

  @override
  State<NotificationsButton> createState() => _NotificationsButtonState();
}

class _NotificationsButtonState extends State<NotificationsButton>
    with ReloadsWhenBack {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: reload);
    reload();
  }

  @override
  void didUpdateWidget(NotificationsButton old) {
    super.didUpdateWidget(old);
    if (old.location != widget.location) reload();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  void reload() => unawaited(context.readApp.countUnread());

  @override
  Widget build(BuildContext context) {
    final unread = context.app.unread;
    final here = widget.location == notificationsPath;
    return IconButton(
      tooltip: switch (unread) {
        0 => 'Notifications',
        1 => 'Notifications : 1 non lue',
        _ => 'Notifications : $unread non lues',
      },
      isSelected: here,
      icon: Badge.count(
        count: unread,
        isLabelVisible: unread > 0,
        child: DuoIcon(DuoIcons.bell, filled: here),
      ),
      onPressed: () => context.go(notificationsPath),
    );
  }
}

/// What the server told the member, the last first; opening the page reads it all, and what is new
/// stays marked until the page is left.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen>
    with ReloadsWhenBack {
  List<AppNotification>? _list;
  Object? _error;

  /// Those unread when the page showed them.
  final _new = <int>{};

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
      final list = await app.notifications();
      if (!mounted) return;
      setState(() {
        _list = list;
        _error = null;
        _new.addAll([
          for (final n in list)
            if (!n.read) n.id,
        ]);
      });
      if (list.any((n) => !n.read)) {
        await app.readNotifications(upTo: list.first.id);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Widget _tile(AppNotification n) {
    final theme = Theme.of(context);
    final isNew = _new.contains(n.id);
    return Card.outlined(
      margin: const EdgeInsets.only(bottom: 8),
      color: isNew ? theme.colorScheme.secondaryContainer : null,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        title: Text(
          n.title,
          style: isNew ? const TextStyle(fontWeight: FontWeight.w600) : null,
        ),
        subtitle: Text('${n.body}\n${frDayDate(n.at)} à ${frTime(n.at)}'),
        trailing: const Icon(LineIcons.caretRight),
        onTap: () => context.go(n.url),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    if (list == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : PageBody(children: [Text(errorText(_error!))]);
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: PageBody(
        children: [
          if (list.isEmpty) const Text('Aucune notification pour l’instant.'),
          for (final n in list) _tile(n),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => context.go('/account'),
              child: const Text('Régler les notifications de mes appareils'),
            ),
          ),
        ],
      ),
    );
  }
}
