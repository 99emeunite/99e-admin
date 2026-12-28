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

/// The way to the notifications, with how many are unread and how many ask for
/// something still to do: asked for again each time the member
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
  void reload() => unawaited(context.readApp.countNotifications());

  @override
  Widget build(BuildContext context) {
    final unread = context.app.unread;
    final toDo = context.app.toDo;
    final counts = [
      if (unread > 0) unread == 1 ? '1 non lue' : '$unread non lues',
      if (toDo > 0) '$toDo à traiter',
    ];
    return BarButton(
      tooltip: counts.isEmpty
          ? 'Notifications'
          : 'Notifications : ${counts.join(', ')}',
      icon: 'notifications',
      isSelected: widget.location == notificationsPath,
      unread: unread,
      toDo: toDo,
      onPressed: () => context.go(notificationsPath),
    );
  }
}

/// What the server told the member, what is still to do before the rest, the last first; opening
/// the page reads it all, and what is new stays marked until the page is left. The marks have the
/// colours of the bell's badges.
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
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        title: Text(
          n.title,
          style: isNew ? const TextStyle(fontWeight: FontWeight.w600) : null,
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${n.body}\n${frDayDate(n.at)} à ${frTime(n.at)}'),
            if (isNew || n.toDo)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Wrap(
                  spacing: 6,
                  children: [
                    if (isNew) const Badge(label: Text('Nouvelle')),
                    if (n.toDo)
                      Badge(
                        label: const Text('À traiter'),
                        backgroundColor: theme.colorScheme.secondary,
                        textColor: theme.colorScheme.onSecondary,
                      ),
                  ],
                ),
              ),
          ],
        ),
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
    final toDo = [
      for (final n in list)
        if (n.toDo) n,
    ];
    final others = [
      for (final n in list)
        if (!n.toDo) n,
    ];
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    );
    return RefreshIndicator(
      onRefresh: _load,
      child: PageBody(
        children: [
          if (list.isEmpty) const Text('Aucune notification pour l’instant.'),
          if (toDo.isNotEmpty) ...[
            heading('À traiter'),
            for (final n in toDo) _tile(n),
            if (others.isNotEmpty) heading('Les autres'),
          ],
          for (final n in others) _tile(n),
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
