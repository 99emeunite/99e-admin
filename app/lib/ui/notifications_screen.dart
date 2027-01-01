import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import '../data/api.dart';
import '../data/app_state.dart';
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
/// colours of the bell's badges. What only informs is put away by its tick or by sliding it aside;
/// what is to do stays until it is done.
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

  /// The member has dealt with [those]: they leave the list at once, and « Annuler » brings them back.
  Future<void> _dismiss(List<AppNotification> those) async {
    final app = context.readApp;
    final messenger = ScaffoldMessenger.of(context);
    final ids = [for (final n in those) n.id];
    setState(
      () => _list = [
        for (final n in _list!)
          if (!ids.contains(n.id)) n,
      ],
    );
    try {
      await app.dismissNotifications(ids, dismissed: true);
    } on ApiException catch (e) {
      if (!mounted) return;
      showError(context, e);
      return _load();
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            ids.length == 1
                ? 'Notification traitée.'
                : '${ids.length} notifications traitées.',
          ),
          action: SnackBarAction(
            label: 'Annuler',
            // The member may have left the page meanwhile.
            onPressed: () => unawaited(_restore(app, ids)),
          ),
        ),
      );
  }

  Future<void> _restore(AppState app, List<int> ids) async {
    try {
      await app.dismissNotifications(ids, dismissed: false);
    } on ApiException catch (e) {
      if (mounted) showError(context, e);
    }
    if (mounted) await _load();
  }

  Widget _dismissedBehind(AlignmentGeometry side) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.secondary,
        borderRadius: BorderRadius.circular(10),
      ),
      alignment: side,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          Icon(LineIcons.check, color: scheme.onSecondary),
          Text(
            'Traitée',
            style: TextStyle(
              color: scheme.onSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(AppNotification n, {required bool canDismiss}) {
    final theme = Theme.of(context);
    final isNew = _new.contains(n.id);
    final card = Card.outlined(
      margin: EdgeInsets.zero,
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
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (isNew) const Badge(label: Text('Nouvelle')),
                    if (n.toDo)
                      Badge(
                        label: const Text('À traiter'),
                        backgroundColor: theme.colorScheme.secondary,
                        textColor: theme.colorScheme.onSecondary,
                      ),
                    if (n.until != null)
                      Text(n.until!, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
          ],
        ),
        trailing: canDismiss
            ? IconButton.outlined(
                tooltip: 'Marquer comme traitée',
                icon: const Icon(LineIcons.check),
                onPressed: () => _dismiss([n]),
              )
            : const Icon(LineIcons.caretRight),
        onTap: () => context.go(n.url),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: canDismiss
          ? Dismissible(
              key: ValueKey(n.id),
              background: _dismissedBehind(Alignment.centerLeft),
              secondaryBackground: _dismissedBehind(Alignment.centerRight),
              onDismissed: (_) => _dismiss([n]),
              child: card,
            )
          : card,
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
    // An administrator signed in as the member leaves their list as it is.
    final canDismiss = !context.app.impersonating;
    return RefreshIndicator(
      onRefresh: _load,
      child: PageBody(
        children: [
          if (list.isEmpty) const Text('Aucune notification pour l’instant.'),
          if (toDo.isNotEmpty) ...[
            heading('À traiter'),
            for (final n in toDo) _tile(n, canDismiss: false),
          ],
          if (others.isNotEmpty)
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (toDo.isNotEmpty) heading('Les autres'),
                if (canDismiss && others.length > 1)
                  TextButton(
                    onPressed: () => _dismiss(others),
                    child: const Text('Tout marquer comme traité'),
                  ),
              ],
            ),
          for (final n in others) _tile(n, canDismiss: canDismiss),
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
