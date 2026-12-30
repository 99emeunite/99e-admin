// Sign in with Google, behind a small interface so widget tests can use a fake.
//
// The OAuth client id is not compiled in: it comes from the server (`/api/auth/status`) at runtime.
// google_sign_in can be initialized only once per process, so switching to a server that announces
// another client id needs an app restart ([GoogleClientChanged]).
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// What the unit's Google account lets the app do.
enum GoogleAccess {
  /// The Drive files this app makes there or is given.
  drive(['https://www.googleapis.com/auth/drive.file']),

  /// The calendars this app makes there, and the list of all, to find those it made before.
  calendar([
    'https://www.googleapis.com/auth/calendar.app.created',
    'https://www.googleapis.com/auth/calendar.calendarlist.readonly',
  ]),

  /// The list of its calendars, and their events, to read and to write those of the schedule.
  meetings([
    'https://www.googleapis.com/auth/calendar.calendarlist.readonly',
    'https://www.googleapis.com/auth/calendar.events',
  ]);

  const GoogleAccess(this.scopes);

  final List<String> scopes;
}

abstract class GoogleAuth {
  /// Prepares sign-in for [clientId]. Calling it again with the same id does nothing;
  /// throws [GoogleClientChanged] if already initialized with another id.
  Future<void> initialize(String clientId);

  /// Shows Google's account picker; null if cancelled. Returns the ID token, or with
  /// [givesServerCode] a code that only the server can exchange for it.
  Future<String?> signIn();

  /// On the web, Google gives an ID token only through its own rendered button; a button of
  /// ours gets a code from the popup instead.
  bool get givesServerCode;

  /// Asks a Google account, in Google's window, for [access] to it: a code that only the server can
  /// exchange, null if cancelled. Where [givesServerCode] only.
  Future<String?> accessCode(GoogleAccess access);

  /// Asks a Google account, in Google's window, for the Drive files this app makes there or is
  /// given: an access token for this page, null if cancelled. Where [givesServerCode] only.
  Future<String?> driveAccessToken();
}

/// [GoogleAuth.initialize] was called with another client id than the first time.
class GoogleClientChanged implements Exception {
  @override
  String toString() => 'GoogleClientChanged';
}

/// [GoogleAuth] on top of the google_sign_in plugin.
class PluginGoogleAuth implements GoogleAuth {
  GoogleSignIn get _plugin => GoogleSignIn.instance;

  String? _clientId;
  Future<void>? _init;

  @override
  Future<void> initialize(String clientId) {
    if (_clientId != null && _clientId != clientId) {
      return Future.error(GoogleClientChanged());
    }
    if (_init != null) return _init!;
    _clientId = clientId;
    // On the web the id is the browser's client id; on Android it is the "server" (web) client
    // whose id becomes the ID token audience, which the server checks.
    final init = _plugin.initialize(
      clientId: kIsWeb ? clientId : null,
      serverClientId: kIsWeb ? null : clientId,
    );
    _init = init;
    // A failed initialization may be retried, with any id.
    init.catchError((Object _) {
      if (identical(_init, init)) {
        _init = null;
        _clientId = null;
      }
    });
    return init;
  }

  @override
  Future<String?> signIn() async {
    try {
      if (givesServerCode) {
        return await _serverCode(const ['openid', 'email', 'profile']);
      }
      final account = await _plugin.authenticate();
      return account.authentication.idToken;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }
  }

  Future<String?> _serverCode(List<String> scopes) async =>
      (await _plugin.authorizationClient.authorizeServer(
        scopes,
      ))?.serverAuthCode;

  @override
  Future<String?> accessCode(GoogleAccess access) async {
    try {
      return await _serverCode(['openid', 'email', ...access.scopes]);
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }
  }

  @override
  Future<String?> driveAccessToken() async {
    try {
      return (await _plugin.authorizationClient.authorizeScopes(
        GoogleAccess.drive.scopes,
      )).accessToken;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }
  }

  @override
  bool get givesServerCode => kIsWeb;
}
