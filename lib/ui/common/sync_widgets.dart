import 'package:flutter/material.dart';

import '../../services/sync/sync_controller.dart';

/// Tirer la liste vers le bas lance une synchro (quand elle est activée).
class SyncRefresh extends StatelessWidget {
  const SyncRefresh({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final sync = SyncController.instance;
    return ListenableBuilder(
      listenable: sync,
      builder: (context, _) =>
          sync.enabled ? RefreshIndicator(onRefresh: sync.syncNow, child: child) : child,
    );
  }
}

/// Recharge l'écran quand la synchro a reçu des changements.
mixin SyncReload<T extends StatefulWidget> on State<T> {
  void onSyncData();

  @override
  void initState() {
    super.initState();
    SyncController.instance.dataVersion.addListener(_changed);
  }

  void _changed() {
    if (mounted) onSyncData();
  }

  @override
  void dispose() {
    SyncController.instance.dataVersion.removeListener(_changed);
    super.dispose();
  }
}

/// Bandeau « Synchronisation en cours… » en bas de tous les écrans, avec
/// l'avancement. Rien quand il n'y a rien à transférer.
class SyncBanner extends StatelessWidget {
  const SyncBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final sync = SyncController.instance;
    return ListenableBuilder(
      listenable: sync,
      builder: (context, _) {
        final visible = sync.syncing && sync.progressTotal > 0;
        final scheme = Theme.of(context).colorScheme;
        return AnimatedSize(
          duration: const Duration(milliseconds: 200),
          child: !visible
              ? const SizedBox(width: double.infinity)
              : Material(
                  color: scheme.secondaryContainer,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      LinearProgressIndicator(
                        value: sync.progressDone / sync.progressTotal,
                        minHeight: 3,
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                        child: Row(
                          children: [
                            Icon(Icons.cloud_sync, size: 18, color: scheme.onSecondaryContainer),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Synchronisation en cours… ${sync.progressDone} / ${sync.progressTotal}',
                                style: TextStyle(color: scheme.onSecondaryContainer, fontSize: 13),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
        );
      },
    );
  }
}
