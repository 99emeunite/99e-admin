import 'package:material_ui/material_ui.dart';

import '../../core/app_info.dart';
import '../../core/models.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../scope.dart';

const driveTitle = 'Google Drive';

/// One copy a day: past two days, at least one was missed.
bool backupLate(DriveLink drive) =>
    drive.backsUp &&
    drive.backedUpAt != null &&
    DateTime.now().difference(drive.backedUpAt!) >= const Duration(days: 2);

/// The Google Drive where the receipts, the attestations and the articles' images go: the one of the Google account an administrator links.
class DrivePart extends StatefulWidget {
  const DrivePart({
    super.key,
    required this.drive,
    required this.clientId,
    required this.apiKey,
    required this.onChanged,
  });

  final DriveLink? drive;

  /// The server's Google client, null where this app cannot link a Drive through it.
  final String? clientId;

  /// The server's browser key, which Google's folder picker needs; null where it has none.
  final String? apiKey;
  final ValueChanged<DriveLink?> onChanged;

  @override
  State<DrivePart> createState() => _DrivePartState();
}

class _DrivePartState extends State<DrivePart> {
  var _busy = false;

  Future<void> _withGoogle(Future<DriveLink?> Function() ask) async {
    setState(() => _busy = true);
    try {
      final drive = await ask();
      if (mounted && drive != null) widget.onChanged(drive);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _unlink() async {
    final drive = widget.drive!;
    if (!await confirm(
      context,
      title: 'Délier le Drive de ${drive.email} ?',
      message:
          'Ce qui y est déjà déposé y reste, mais $appName n’y aura plus accès.${drive.backsUp ? ' La base de données n’y sera plus sauvegardée.' : ''}',
      action: 'Délier',
    )) {
      return;
    }
    if (!mounted) return;
    try {
      await context.readApp.unlinkDrive();
      if (mounted) widget.onChanged(null);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final drive = widget.drive;
    final clientId = widget.clientId;
    final apiKey = widget.apiKey;
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall;
    final app = context.readApp;
    final canLink =
        clientId != null && (app.googleAuth?.givesServerCode ?? false);
    final canChoose = canLink && apiKey != null && app.pickDriveFolder != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(driveTitle, style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(
          'Les tickets et les factures de la Compta, les attestations fiscales, les images des articles des Ventes et les rapports des CU vont dans le Google Drive du compte relié ici, dans le dossier de $appName ou celui que tu choisis, sous « Compta », « Attestations », « articles » et « CU ». Qui a accès à ce dossier les voit tous.',
          style: small,
        ),
        const SizedBox(height: 16),
        if (drive == null)
          const Text('Aucun Google Drive n’est relié.')
        else ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const AppIcon(AppIcons.googleDriveLogo),
            title: Text('Drive de ${drive.email}'),
            subtitle: Text('Relié le ${frDate(drive.linkedAt)}'),
            trailing: IconButton(
              tooltip: 'Délier le Drive',
              icon: const AppIcon(AppIcons.linkBreak),
              onPressed: _unlink,
            ),
          ),
          if (drive.accessLost)
            Text(
              accessLostText,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          Text('Dossier « ${drive.folderName} »'),
          SelectableText(drive.folderUrl, style: small),
          if (drive.backsUp) ...[
            const SizedBox(height: 8),
            _BackupState(drive),
          ],
          if (canChoose) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () => _withGoogle(
                        () => app.chooseDriveFolder(clientId, apiKey),
                      ),
                icon: const AppIcon(AppIcons.folderOpen),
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
              onPressed: _busy
                  ? null
                  : () => _withGoogle(() => app.linkDrive(clientId)),
              icon: const AppIcon(AppIcons.link),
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
    );
  }
}

class _BackupState extends StatelessWidget {
  const _BackupState(this.drive);

  final DriveLink drive;

  @override
  Widget build(BuildContext context) {
    final at = drive.backedUpAt;
    if (at == null) {
      return const Text(
        'La base de données n’est pas encore sauvegardée dans ce Drive.',
      );
    }
    final when = '${frDate(at)} à ${frTime(at)}';
    return backupLate(drive)
        ? Text(
            'La base de données n’est plus sauvegardée depuis le $when : relie à nouveau ce compte Google.',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          )
        : Text('Dernière sauvegarde de la base de données : $when');
  }
}
