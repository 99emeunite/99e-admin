import 'web_version_io.dart'
    if (dart.library.js_interop) 'web_version_web.dart'
    as device;

/// The web app the browser runs: the commit it was compiled from, and what opens in its place the
/// one the server has now.
typedef WebVersion = ({String revision, Future<void> Function() openLatest});

const _revision = String.fromEnvironment('REVISION');

/// Null in the phones' apps, updated by their store, and in a build that names no commit.
final WebVersion? deviceWebVersion = switch (device.openLatest) {
  final openLatest? when _revision.isNotEmpty => (
    revision: _revision,
    openLatest: openLatest,
  ),
  _ => null,
};
