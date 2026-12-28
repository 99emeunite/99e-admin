import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import '../data/api.dart';
import 'messages.dart';
import 'scope.dart';

/// Whether this device shows the member's notifications, and which types their devices show; the
/// list of the app (notifications_screen.dart) has them all anyway.
class NotificationSettings extends StatefulWidget {
  const NotificationSettings({super.key});

  @override
  State<NotificationSettings> createState() => _NotificationSettingsState();
}

class _NotificationSettingsState extends State<NotificationSettings> {
  /// Null where the device shows none.
  bool? _here;
  List<NotificationType>? _types;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final app = context.readApp;
    try {
      final here = await app.notified();
      final types = await app.notificationTypes();
      if (!mounted) return;
      setState(() {
        _here = here;
        _types = types;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _showHere(bool on) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final done = await context.readApp.setNotified(on);
      if (!mounted) return;
      setState(() => _here = on && done);
      if (!done) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'Les notifications sont refusées sur cet appareil : autorise-les pour 99e Admin dans les réglages du navigateur, puis réessaie.',
            ),
          ),
        );
      }
    } on ApiException catch (e) {
      if (mounted) showError(context, e);
    } catch (_) {
      // The browser's own refusal: some block every push service.
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Ce navigateur n’a pas pu s’abonner aux notifications : il bloque peut-être son service de notifications.',
          ),
        ),
      );
    }
  }

  Future<void> _try() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final sent = await context.readApp.tryNotification();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            sent == 0
                ? 'La notification d’essai n’est pas partie : désactive puis réactive les notifications.'
                : 'Notification d’essai envoyée : elle arrive dans un instant.',
          ),
        ),
      );
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _set(NotificationType type, bool on) async {
    try {
      await context.readApp.setNotificationType(type.id, on);
      if (!mounted) return;
      setState(
        () => _types = [
          for (final t in _types!)
            t.id == type.id
                ? (
                    id: t.id,
                    group: t.group,
                    title: t.title,
                    detail: t.detail,
                    on: on,
                  )
                : t,
        ],
      );
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  List<Widget> _device() {
    final here = _here;
    if (here == null) {
      return [
        Text(
          context.readApp.push?.supported == false
              ? 'Ce navigateur n’affiche pas de notifications. Sur un iPhone, ajoute d’abord 99e Admin à l’écran d’accueil (Partager › Sur l’écran d’accueil), puis ouvre-le de là.'
              : 'L’application n’affiche pas de notifications sur cet appareil : tu les retrouves toutes ici, par la cloche en haut de la page.',
        ),
      ];
    }
    return [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Notifications sur cet appareil'),
        subtitle: const Text('Affichées même quand l’application est fermée.'),
        value: here,
        onChanged: _showHere,
      ),
      if (here)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: _try,
            child: const Text('Envoyer une notification d’essai'),
          ),
        ),
    ];
  }

  Widget _choices(List<NotificationType> types) {
    final theme = Theme.of(context);
    final off = types.where((t) => !t.on).length;
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      title: const Text('Détails'),
      subtitle: Text(switch (off) {
        0 => 'Tous les types sont activés',
        1 => '1 type désactivé',
        _ => '$off types désactivés',
      }),
      children: [
        const Text(
          'Choisis celles que tes appareils affichent. La cloche les garde toutes, même celles que tu désactives ici.',
        ),
        for (final (i, type) in types.indexed) ...[
          if (i == 0 || types[i - 1].group != type.group) ...[
            const SizedBox(height: 12),
            Text(type.group, style: theme.textTheme.titleSmall),
          ],
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(type.title),
            subtitle: Text(type.detail),
            value: type.on,
            onChanged: (on) => _set(type, on),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final types = _types;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Notifications', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        if (_error != null)
          Text(errorText(_error!))
        else if (types != null) ...[
          ..._device(),
          if (types.isNotEmpty) _choices(types),
        ],
      ],
    );
  }
}
