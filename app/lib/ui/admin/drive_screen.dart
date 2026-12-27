import 'package:material_ui/material_ui.dart';

import '../../core/app_info.dart';
import '../../core/models.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';

/// The Google Drive where the receipts and the attestations go: the one of the Google account an administrator links.
class DriveScreen extends StatefulWidget {
  const DriveScreen({super.key});

  @override
  State<DriveScreen> createState() => _DriveScreenState();
}

class _DriveScreenState extends State<DriveScreen> with ReloadsWhenBack {
  DriveLink? _drive;

  /// The server's Google client, null where this app cannot link a Drive through it.
  String? _clientId;

  /// The server's browser key, which Google's folder picker needs; null where it has none.
  String? _apiKey;
  var _loaded = false;
  var _busy = false;
  Object? _error;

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
      final drive = await app.drive();
      final status = await app.authStatus();
      if (!mounted) return;
      setState(() {
        _drive = drive;
        _clientId = status.googleClientId;
        _apiKey = status.googleApiKey;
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

  Future<void> _choose() async {
    setState(() => _busy = true);
    try {
      final drive = await context.readApp.chooseDriveFolder(
        _clientId!,
        _apiKey!,
      );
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
          'Ce qui y est déjà déposé y reste, mais $appName n’y aura plus accès.${_drive!.backsUp ? ' La base de données n’y sera plus sauvegardée.' : ''}',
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
    final canChoose = canLink && _apiKey != null && app.pickDriveFolder != null;
    return RefreshIndicator(
      onRefresh: _load,
      child: PageBody(
        children: [
          Text(
            'Les tickets et les factures de la Compta et les attestations fiscales vont dans le Google Drive du compte relié ici, dans le dossier de $appName ou celui que vous choisissez, sous « Compta » et « Attestations ». Qui a accès à ce dossier voit les deux.',
            style: small,
          ),
          const SizedBox(height: 16),
          if (drive == null)
            const Text('Aucun Google Drive n’est relié.')
          else ...[
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const DuoIcon(DuoIcons.googleDriveLogo),
              title: Text('Drive de ${drive.email}'),
              subtitle: Text('Relié le ${frDate(drive.linkedAt)}'),
              trailing: IconButton(
                tooltip: 'Délier',
                icon: const DuoIcon(DuoIcons.linkBreak),
                onPressed: _unlink,
              ),
            ),
            Text('Dossier « ${drive.folderName} »'),
            SelectableText(drive.folderUrl, style: small),
            if (drive.backsUp) ...[
              const SizedBox(height: 8),
              _BackupState(drive.backedUpAt),
            ],
            if (canChoose) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : _choose,
                  icon: const DuoIcon(DuoIcons.folderOpen),
                  label: const Text('Choisir le dossier'),
                ),
              ),
            ],
          ],
          const SizedBox(height: 16),
          if (canLink)
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: _busy ? null : _link,
                icon: const DuoIcon(DuoIcons.link),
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

class _BackupState extends StatelessWidget {
  const _BackupState(this.at);

  final DateTime? at;

  @override
  Widget build(BuildContext context) {
    final at = this.at;
    if (at == null) {
      return const Text(
        'La base de données n’est pas encore sauvegardée dans ce Drive.',
      );
    }
    final when = '${frDate(at)} à ${frTime(at)}';
    // One copy a day: past two days, at least one was missed.
    return DateTime.now().difference(at) < const Duration(days: 2)
        ? Text('Dernière sauvegarde de la base de données : $when')
        : Text(
            'La base de données n’est plus sauvegardée depuis le $when : reliez à nouveau ce compte Google.',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          );
  }
}
