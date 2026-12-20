/*
* Écran des paramètres de l'application.
* Permet de configurer les notifications pour les rappels d'arrosage, fertilisation et rempotage.
* Affiche aussi des informations sur l'application (version, développeur).
*/

import '../../services/sync/sync_controller.dart';
import 'sync_screen.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../../services/preferences_service.dart';
import '../../services/backup_service.dart';
import 'package:file_picker/file_picker.dart';
import '../../services/notification_service.dart';
import 'my_plants_screen.dart';
import '../theme/app_theme.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _version = "";
  
  // États des switchs
  bool _notifyWater = true;
  bool _notifyFertilizer = true;
  bool _notifyRepot = true;
  TimeOfDay _notifTime = const TimeOfDay(hour: 9, minute: 0);

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    // 1. Version
    final info = await PackageInfo.fromPlatform();
    
    // 2. Préférences
    final prefs = PreferencesService();
    final water = await prefs.getBool(PreferencesService.keyNotifyWater);
    final fert = await prefs.getBool(PreferencesService.keyNotifyFertilizer);
    final repot = await prefs.getBool(PreferencesService.keyNotifyRepot);
    final time = await prefs.getNotificationTime();

    setState(() {
      _version = info.version;
      _notifyWater = water;
      _notifyFertilizer = fert;
      _notifyRepot = repot;
      _notifTime = time;
    });
  }

  // Action quand on clique sur un switch
  Future<void> _toggleSetting(String key, bool currentValue, Function(bool) updateState) async {
    final newValue = !currentValue;
    await PreferencesService().setBool(key, newValue);
    setState(() {
      updateState(newValue);
    });
    // Les rappels déjà programmés suivent le nouveau réglage
    await NotificationService().rescheduleAll();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Paramètres"),
        backgroundColor: context.barBg,
        foregroundColor: context.onBar,
      ),
      body: ListView(
        children: [
          _buildSectionTitle("Synchronisation"),
          ListenableBuilder(
            listenable: SyncController.instance,
            builder: (context, _) {
              final sync = SyncController.instance;
              return ListTile(
                leading: Icon(sync.enabled ? Icons.cloud_done : Icons.cloud_outlined),
                title: const Text("Google Drive"),
                subtitle: Text(sync.enabled
                    ? (sync.email ?? "Connecté")
                    : "Retrouver tes plantes sur un autre appareil"),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SyncScreen())),
              );
            },
          ),

          _buildSectionTitle("Apparence"),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: ValueListenableBuilder<ThemeMode>(
              valueListenable: ThemeController.instance,
              builder: (context, mode, _) => SegmentedButton<ThemeMode>(
                segments: const [
                  ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.brightness_auto), label: Text("Auto")),
                  ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode), label: Text("Clair")),
                  ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode), label: Text("Sombre")),
                ],
                selected: {mode},
                onSelectionChanged: (s) => ThemeController.instance.set(s.first),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text("Auto suit le réglage du téléphone.", style: TextStyle(fontSize: 12, color: context.muted)),
          ),

          _buildSectionTitle("Notifications"),
          
          SwitchListTile(
            title: const Text("Rappels d'arrosage"),
            subtitle: const Text("Soyez prévenu quand une plante a soif"),
            secondary: const Icon(Icons.water_drop, color: Colors.blue),
            value: _notifyWater,
            onChanged: (val) => _toggleSetting(PreferencesService.keyNotifyWater, _notifyWater, (v) => _notifyWater = v),
          ),
          
          SwitchListTile(
            title: const Text("Rappels de fertilisation"),
            subtitle: const Text("Pour ne pas oublier l'engrais"),
            secondary: const Icon(Icons.science, color: Colors.purple),
            value: _notifyFertilizer,
            onChanged: (val) => _toggleSetting(PreferencesService.keyNotifyFertilizer, _notifyFertilizer, (v) => _notifyFertilizer = v),
          ),
          
          SwitchListTile(
            title: const Text("Rappels de rempotage"),
            subtitle: const Text("Une fois par an ou tous les 2 ans"),
            secondary: const Icon(Icons.change_circle, color: Colors.orange),
            value: _notifyRepot,
            onChanged: (val) => _toggleSetting(PreferencesService.keyNotifyRepot, _notifyRepot, (v) => _notifyRepot = v),
          ),

          const Divider(height: 32),

          ListTile(
            leading: const Icon(Icons.access_time),
            title: const Text("Heure du résumé quotidien"),
            subtitle: Text(_notifTime.format(context)), // Variable à créer dans le State
            onTap: () async {
              final picked = await showTimePicker(
                context: context,
                initialTime: _notifTime,
              );
              if (picked != null) {
                await PreferencesService().setNotificationTime(picked);
                setState(() => _notifTime = picked);
                
                // Petit feedback + Action lourde
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Reprogrammation des rappels...")));
                }
                await NotificationService().rescheduleAll();
              }
            },
          ),

          ListTile(
            leading: const Icon(Icons.notifications_active_outlined),
            title: const Text("Voir le résumé d'aujourd'hui"),
            subtitle: const Text("Une seule notification par jour regroupe tous les soins"),
            onTap: () async {
              final shown = await NotificationService().showTodayNow();
              if (!shown && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text("Rien à faire aujourd'hui : pas de notification 🌿")),
                );
              }
            },
          ),

          _buildSectionTitle("Données"),

          // BOUTON SAUVEGARDER
          ListTile(
            leading: const Icon(Icons.upload_file, color: Colors.blue),
            title: const Text("Sauvegarder mes données"),
            subtitle: const Text("Export (Zip)"),
            onTap: () async {
              // On demande à l'utilisateur ce qu'il préfère
              final choice = await showModalBottomSheet<String>(
                context: context,
                builder: (ctx) => SafeArea(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ListTile(
                        leading: const Icon(Icons.share),
                        title: const Text("Envoyer / Partager"),
                        subtitle: const Text("Via Email, Drive, WhatsApp..."),
                        onTap: () => Navigator.pop(ctx, 'share'),
                      ),
                      ListTile(
                        leading: const Icon(Icons.save_alt),
                        title: const Text("Enregistrer sur le téléphone"),
                        subtitle: const Text("Dans Téléchargements ou autre"),
                        onTap: () => Navigator.pop(ctx, 'save'),
                      ),
                    ],
                  ),
                ),
              );

              if (choice == null) return; // Annulé

              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Préparation...")));
              }

              try {
                if (choice == 'share') {
                  await BackupService().exportViaShare();
                } else {
                  final success = await BackupService().exportToDevice();
                  if (success) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Sauvegarde enregistrée avec succès ! ✅")));
                    }
                  }
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Erreur : $e"), backgroundColor: Colors.red));
                }
              }
            },
          ),

          // BOUTON RESTAURER
          ListTile(
            leading: const Icon(Icons.restore, color: Colors.orange),
            title: const Text("Restaurer une sauvegarde"),
            subtitle: const Text("Importer un fichier .zip"),
            onTap: () async {
              // 1. Avertissement avant d'écraser
              final confirm = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text("Attention"),
                  content: const Text("La restauration va REMPLACER toutes vos données actuelles par celles du fichier.\n\nVoulez-vous continuer ?"),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("Annuler")),
                    TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text("Continuer", style: TextStyle(color: Colors.red))),
                  ],
                ),
              );

              if (confirm != true) return;

              // 2. Sélection du fichier
              try {
                FilePickerResult? result = await FilePicker.platform.pickFiles(
                  type: FileType.custom,
                  allowedExtensions: ['zip'], // On filtre pour n'accepter que les zips
                );

                if (result != null) {
                  final path = result.files.single.path!;
                  
                  // 3. Import
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text("Restauration en cours...")),
                  );
                  }
                  
                  final report = await BackupService().importData(path);
                  // Tout sera relu et renvoyé : les autres appareils suivent
                  await SyncController.instance.afterRestore();

                  // 4. Bilan, puis retour à la liste des plantes avec les données restaurées
                  if (context.mounted) {
                    await showDialog(
                      context: context,
                      barrierDismissible: false,
                      builder: (ctx) => AlertDialog(
                        title: Text(report.missingPhotos.isEmpty ? "Restauration réussie ✅" : "Restauration terminée ⚠️"),
                        content: SingleChildScrollView(
                          child: Text(_reportText(report)),
                        ),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("OK")),
                        ],
                      ),
                    );
                  }
                  if (context.mounted) {
                    Navigator.of(context).pushAndRemoveUntil(
                      MaterialPageRoute(builder: (_) => const MyPlantsScreen()),
                      (route) => false,
                    );
                  }
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text("Erreur lors de l'import : $e"), backgroundColor: Colors.red),
                  );
                }
              }
            },
          ),
          const Divider(height: 32),

          _buildSectionTitle("Application"),

          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text("Version"),
            subtitle: Text(_version.isNotEmpty ? _version : "Chargement..."),
          ),
          ListTile(
            leading: const Icon(Icons.developer_mode),
            title: const Text("Développé avec ❤️"),
            subtitle: const Text("Flutter & Dart"),
          ),
        ],
      ),
    );
  }

  String _reportText(ImportReport r) {
    final lines = <String>[
      "🌿 ${r.plants} plante(s)",
      "📖 ${r.events} entrée(s) de journal",
      "📷 ${r.albumPhotos} photo(s) d'album",
      "🗂️ ${r.photoFiles} fichier(s) photo restauré(s)",
      r.settingsRestored ? "⚙️ Réglages des rappels restaurés" : "⚙️ Réglages des rappels : non inclus dans cette sauvegarde",
    ];
    if (r.missingPhotos.isNotEmpty) {
      lines.add("");
      lines.add("${r.missingPhotos.length} photo(s) introuvable(s) dans la sauvegarde. "
          "Si l'ancienne application est encore installée, ne la désinstallez pas avant d'avoir vérifié.");
    }
    return lines.join("\n");
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          color: Theme.of(context).colorScheme.primary,
          fontWeight: FontWeight.bold,
          fontSize: 13,
        ),
      ),
    );
  }
}