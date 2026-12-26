import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'push_device.dart';

/// The app's id in its Firebase project, for a build made with it: android/app/build.gradle.kts
/// then gives Android what Firebase starts with. iOS would need Apple's own service set up.
const _firebaseAppId = String.fromEnvironment('FIREBASE_APP_ID');

final PushDevice? pushDevice = Platform.isAndroid && _firebaseAppId.isNotEmpty
    ? _FirebasePush()
    : null;

class _FirebasePush implements PushDevice {
  /// Firebase gives any app a token: this tells that the member asked for the notifications here.
  static const _asked = 'push.asked';

  late final Future<FirebaseMessaging> _messaging = Firebase.initializeApp()
      .then((_) => FirebaseMessaging.instance);

  @override
  bool get supported => true;

  @override
  bool get throughFirebase => true;

  // The plugin would rather register the app by its installation id, which an app opts into and a
  // server then sends to; the server sends to a token, which is what Firebase gives by default.
  Future<PushSubscription?> _token() async {
    // ignore: deprecated_member_use
    final token = await (await _messaging).getToken();
    return token == null ? null : {'token': token};
  }

  @override
  Future<PushSubscription?> subscription() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_asked) == true ? _token() : null;
  }

  @override
  Future<PushSubscription?> subscribe(String key) async {
    final settings = await (await _messaging).requestPermission();
    if (settings.authorizationStatus != AuthorizationStatus.authorized) {
      return null;
    }
    final subscription = await _token();
    if (subscription != null) {
      await (await SharedPreferences.getInstance()).setBool(_asked, true);
    }
    return subscription;
  }

  @override
  Future<void> unsubscribe() async {
    await (await SharedPreferences.getInstance()).remove(_asked);
    // ignore: deprecated_member_use
    await (await _messaging).deleteToken();
  }

  @override
  late final Stream<PushMessage> messages = _listen();

  Stream<PushMessage> _listen() {
    final listened = <StreamSubscription<RemoteMessage>>[];
    late final StreamController<PushMessage> received;
    void add(RemoteMessage message, {required bool opened}) {
      final shown = message.notification;
      final url = message.data['url'];
      if (shown == null || url is! String) return;
      received.add((
        title: shown.title ?? '',
        body: shown.body ?? '',
        url: url,
        opened: opened,
      ));
    }

    received = StreamController<PushMessage>(
      onListen: () async {
        final messaging = await _messaging;
        // The notification that started the app, if one did.
        final first = await messaging.getInitialMessage();
        if (first != null) add(first, opened: true);
        listened
          ..add(
            FirebaseMessaging.onMessageOpenedApp.listen(
              (m) => add(m, opened: true),
            ),
          )
          ..add(
            FirebaseMessaging.onMessage.listen((m) => add(m, opened: false)),
          );
      },
      onCancel: () async {
        for (final listening in listened) {
          await listening.cancel();
        }
        await received.close();
      },
    );
    return received.stream;
  }
}
