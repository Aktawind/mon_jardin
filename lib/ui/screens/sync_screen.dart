import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/sync/sync_controller.dart';
import '../theme/app_theme.dart';

/// Réglages de la synchronisation Google Drive.
class SyncScreen extends StatelessWidget {
  const SyncScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final sync = SyncController.instance;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Synchronisation'),
        backgroundColor: context.barBg,
        foregroundColor: context.onBar,
      ),
      body: ListenableBuilder(
        listenable: sync,
        builder: (context, _) => sync.enabled ? _Connected(sync) : _Intro(sync),
      ),
    );
  }
}

class _Intro extends StatelessWidget {
  const _Intro(this.sync);

  final SyncController sync;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Icon(Icons.cloud_sync, size: 64, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 16),
        Text('Tes plantes sur tous tes appareils', style: text.titleLarge, textAlign: TextAlign.center),
        const SizedBox(height: 16),
        const Text(
          "Sève range tes plantes, ton journal et tes photos dans un dossier « $syncFolderName » "
          "de ton Google Drive. Connecte le même compte sur un autre téléphone ou une tablette : "
          "tout s'y retrouve, et chaque modification passe d'un appareil à l'autre.",
        ),
        const SizedBox(height: 12),
        Text(
          "Sève ne voit que ce dossier, rien d'autre de ton Drive.",
          style: text.bodySmall,
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: sync.connect,
          icon: const Icon(Icons.login),
          label: const Text('Se connecter à Google Drive'),
        ),
        if (sync.connectFailed) ...[
          const SizedBox(height: 16),
          Text(
            'La connexion n\'a pas abouti.${sync.error == null ? '' : '\n${sync.error}'}',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
      ],
    );
  }
}

class _Connected extends StatelessWidget {
  const _Connected(this.sync);

  final SyncController sync;

  String _status() {
    switch (sync.phase) {
      case SyncPhase.syncing:
        return sync.progressTotal == 0
            ? 'Synchronisation en cours…'
            : 'Synchronisation en cours… ${sync.progressDone} / ${sync.progressTotal}';
      case SyncPhase.offline:
        return 'Pas de réseau : la synchro reprendra toute seule.';
      case SyncPhase.signInRequired:
        return 'La connexion Google est à refaire.';
      case SyncPhase.error:
        return 'La dernière synchro n\'a pas abouti.';
      default:
        final last = sync.lastSync;
        if (last == null) return 'Pas encore synchronisé.';
        final today = DateUtils.isSameDay(last, DateTime.now());
        final when = DateFormat(today ? "'aujourd''hui à' HH:mm" : "'le' d MMMM 'à' HH:mm", 'fr_FR').format(last);
        return 'À jour, dernière synchro $when.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final initial = (sync.name.isNotEmpty ? sync.name : sync.email ?? '?').characters.first.toUpperCase();
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        ListTile(
          leading: CircleAvatar(
            backgroundColor: scheme.primaryContainer,
            child: Text(initial, style: TextStyle(color: scheme.onPrimaryContainer)),
          ),
          title: Text(sync.name.isNotEmpty ? sync.name : (sync.email ?? '')),
          subtitle: Text(sync.name.isNotEmpty ? (sync.email ?? '') : 'Dossier « $syncFolderName »'),
        ),
        const Divider(),
        ListTile(
          leading: Icon(
            switch (sync.phase) {
              SyncPhase.error || SyncPhase.signInRequired => Icons.error_outline,
              SyncPhase.offline => Icons.cloud_off,
              _ => Icons.cloud_done,
            },
            color: switch (sync.phase) {
              SyncPhase.error || SyncPhase.signInRequired => scheme.error,
              _ => scheme.primary,
            },
          ),
          title: Text(_status()),
          subtitle: sync.phase == SyncPhase.error && sync.error != null
              ? Text(sync.error!, style: Theme.of(context).textTheme.bodySmall)
              : (sync.lastSync != null && sync.phase == SyncPhase.idle && sync.lastUploaded + sync.lastDownloaded > 0)
                  ? Text('${sync.lastUploaded} envoyé(s), ${sync.lastDownloaded} reçu(s)')
                  : null,
        ),
        if (sync.syncing && sync.progressTotal > 0)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: LinearProgressIndicator(value: sync.progressDone / sync.progressTotal),
          ),
        if (sync.lastConflicts > 0)
          ListTile(
            leading: const Icon(Icons.merge_type),
            title: Text(
              '${sync.lastConflicts} élément(s) modifié(s) sur deux appareils à la fois : '
              'la modification la plus récente a été gardée.',
            ),
            subtitle: Text("L'autre version est conservée dans le dossier « history » de Drive."),
          ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: sync.phase == SyncPhase.signInRequired
              ? FilledButton.icon(
                  onPressed: sync.connect,
                  icon: const Icon(Icons.login),
                  label: const Text('Se reconnecter'),
                )
              : FilledButton.icon(
                  onPressed: sync.syncing ? null : sync.syncNow,
                  icon: const Icon(Icons.sync),
                  label: const Text('Synchroniser maintenant'),
                ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: OutlinedButton(
            onPressed: () => _confirmDisconnect(context),
            child: const Text('Se déconnecter'),
          ),
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            "La synchro se fait toute seule : à l'ouverture, quelques secondes après une "
            "modification, et environ toutes les heures en arrière-plan. Tu peux aussi tirer "
            "la liste des plantes, Aujourd'hui ou le calendrier vers le bas.",
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }

  Future<void> _confirmDisconnect(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Se déconnecter ?'),
        content: const Text(
          "Les plantes restent sur cet appareil et dans ton Drive ; elles ne se "
          "synchronisent simplement plus. En te reconnectant au même compte, tout reprend où "
          "c'en était.",
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Se déconnecter')),
        ],
      ),
    );
    if (ok == true) await sync.disconnect();
  }
}
