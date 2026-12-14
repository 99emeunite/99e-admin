import 'drive_picker_io.dart'
    if (dart.library.js_interop) 'drive_picker_web.dart'
    as device;

/// Shows Google's window where the account of [accessToken] picks a folder of its Drive: its id,
/// null if the window is closed. [appId] is the number of the Google Cloud project of the app's
/// client: the folder picked is opened to that app.
typedef PickDriveFolder =
    Future<String?> Function({
      required String accessToken,
      required String apiKey,
      required String appId,
    });

/// Google's picker exists in the browser only.
const PickDriveFolder? devicePickDriveFolder = device.pickDriveFolder;
