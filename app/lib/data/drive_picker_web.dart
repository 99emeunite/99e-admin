import 'dart:js_interop';

/// Google's picker, opened by web/drive-picker.js.
@JS('pickDriveFolder')
external JSPromise<JSString?> _pick(
  JSString accessToken,
  JSString apiKey,
  JSString appId,
);

Future<String?> pickDriveFolder({
  required String accessToken,
  required String apiKey,
  required String appId,
}) async =>
    (await _pick(accessToken.toJS, apiKey.toJS, appId.toJS).toDart)?.toDart;
