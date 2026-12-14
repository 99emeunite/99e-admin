import 'package:flutter/material.dart';

import '../../core/app_info.dart';
import '../../core/models.dart';
import '../dialogs.dart';
import '../messages.dart';
import '../scope.dart';
import '../shell.dart';

/// The Google Drive where the receipts go: the one of the Google account an administrator links.
class DriveScreen extends StatefulWidget {
  const DriveScreen({super.key});

  @override
  State<DriveScreen> createState() => _DriveScreenState();
}

class _DriveScreenState extends State<DriveScreen> {
  DriveLink? _drive;

  /// The server's Google client, null where this app cannot link a Drive through it.
  String? _clientId;
  var _loaded = false;
  var _busy = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final app = context.readApp;
    try {
      final drive = await app.drive();
      final clientId = (await app.authStatus()).googleClientId;
      if (!mounted) return;
      setState(() {
        _drive = drive;
        _clientId = clientId;
        _loaded = true;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _link() async {
    setState(() => _busy = true);
    try {
      final drive = await context.readApp.linkDrive(_clientId!);
      if (mounted && drive != null) setState(() => _drive = drive);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _unlink() async {
    if (!await confirm(
      context,
      title: 'Délier le Drive de ${_drive!.email} ?',
      message:
          'Ce qui y est déjà déposé y reste, mais $appName n’y aura plus accès.',
      action: 'Délier',
    )) {
      return;
    }
    if (!mounted) return;
    try {
      await context.readApp.unlinkDrive();
      if (mounted) setState(() => _drive = null);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : PageBody(children: [Text(errorText(_error!))]);
    }
    final drive = _drive;
    final small = Theme.of(context).textTheme.bodySmall;
    final app = context.readApp;
    final canLink =
        _clientId != null && (app.googleAuth?.givesServerCode ?? false);
    return RefreshIndicator(
      onRefresh: _load,
      child: PageBody(
        children: [
          Text(
            'Les tickets de caisse que scannent les comptables vont dans un Google Drive : celui du compte Google relié ici. $appName y crée un dossier « $appName » et n’y voit que ce qu’il y dépose.',
            style: small,
          ),
          const SizedBox(height: 16),
          if (drive == null)
            const Text('Aucun Google Drive n’est relié.')
          else ...[
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.add_to_drive_outlined),
              title: Text('Drive de ${drive.email}'),
              subtitle: Text('Relié le ${frDate(drive.linkedAt)}'),
              trailing: IconButton(
                tooltip: 'Délier',
                icon: const Icon(Icons.link_off),
                onPressed: _unlink,
              ),
            ),
            SelectableText(drive.folderUrl, style: small),
          ],
          const SizedBox(height: 16),
          if (canLink)
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: _busy ? null : _link,
                icon: const Icon(Icons.link),
                label: Text(
                  drive == null
                      ? 'Relier un Google Drive'
                      : 'Relier un autre compte',
                ),
              ),
            )
          else
            Text(
              app.googleAuth?.givesServerCode ?? false
                  ? 'La connexion avec Google n’est pas configurée sur ce serveur : aucun Drive ne peut y être relié.'
                  : 'Un Google Drive se relie depuis l’application web.',
              style: small,
            ),
        ],
      ),
    );
  }
}
