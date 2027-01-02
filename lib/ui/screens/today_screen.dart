/*
* « Aujourd'hui » : les soins du jour, comme dans la notification quotidienne.
* S'ouvre en touchant la notification, ou depuis le menu de gauche.
*/

import '../common/sync_widgets.dart';
import '../../services/sync/sync_controller.dart';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'package:intl/intl.dart';
import '../../data/database_service.dart';
import '../../models/plant.dart';
import '../../services/daily_digest.dart';
import '../../services/notification_service.dart';
import '../../services/photo_storage.dart';
import '../common/main_drawer.dart';
import '../common/task_done.dart';
import '../common/holiday_banner.dart';
import '../../models/calendar_task.dart';
import 'plant_detail_screen.dart';

class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> with SyncReload {
  @override
  void onSyncData() => _load();

  DailyDigest? _digest;
  final _banner = GlobalKey<HolidayBannerState>();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final digest = await NotificationService().digestFor(DateTime.now(), full: true);
    if (mounted) setState(() => _digest = digest);
    _banner.currentState?.reload();
  }

  Future<void> _water(Plant plant) async {
    await DatabaseService().updatePlantWatering(plant.id);
    await NotificationService().rescheduleAll();
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text("${plant.displayName} a été arrosée ! 💧")),
    );
  }

  Future<void> _open(Plant plant) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => PlantDetailScreen(plant: plant)));
    await _load(); // Soins faits depuis la fiche
  }

  @override
  Widget build(BuildContext context) {
    final digest = _digest;
    final canPop = Navigator.of(context).canPop();
    return Scaffold(
      // Ouvert depuis la notification : bouton retour ; depuis le menu : menu de gauche
      drawer: canPop ? null : const MainDrawer(currentIndex: 7),
      appBar: AppBar(
        title: Text("Aujourd'hui, ${DateFormat('EEEE d MMMM', 'fr_FR').format(DateTime.now())}"),
      ),
      body: digest == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: () async {
                await SyncController.instance.syncNow();
                await _load();
              },
              child: digest.isEmpty ? _buildEmpty() : _buildList(digest),
            ),
    );
  }

  Widget _buildEmpty() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        HolidayBanner(key: _banner, onChanged: _load),
        const SizedBox(height: 120),
        Icon(Icons.spa, size: 64, color: context.tint(Colors.green)),
        const SizedBox(height: 16),
        Text(
          "Rien à faire aujourd'hui 🌿",
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16, color: context.muted),
        ),
      ],
    );
  }

  Widget _buildList(DailyDigest digest) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        HolidayBanner(key: _banner, onChanged: _load),
        if (digest.water.isNotEmpty) ...[
          _section(Icons.water_drop, Colors.blue, "Arroser"),
          for (final entry in digest.water)
            _tile(entry, trailing: IconButton(
              icon: Icon(Icons.water_drop, color: Theme.of(context).colorScheme.primary, size: 30),
              tooltip: "Arroser",
              onPressed: () => _water(entry.plant),
            )),
        ],
        if (digest.fertilizer.isNotEmpty) ...[
          _section(Icons.science, Colors.purple, "Engrais"),
          for (final entry in digest.fertilizer)
            _tile(entry, trailing: TaskButtons(task: _task(entry, TaskType.fertilizer), onChanged: _load)),
        ],
        if (digest.repot.isNotEmpty) ...[
          _section(Icons.change_circle, Colors.orange, "Rempoter"),
          for (final entry in digest.repot)
            _tile(entry, trailing: TaskButtons(task: _task(entry, TaskType.repot), onChanged: _load)),
        ],
        if (digest.monthTasks.isNotEmpty) ...[
          _section(Icons.calendar_month, Colors.green, "Ce mois-ci"),
          for (final task in digest.monthTasks)
            ListTile(
              leading: _avatar(task.plant),
              title: Text(task.plant.displayName),
              subtitle: Text("${_capitalize(monthTaskVerb(task.type))} · ${task.subtitle}"),
              trailing: TaskButtons(task: task, onChanged: _load),
              onTap: () => _open(task.plant),
            ),
        ],
      ],
    );
  }

  CalendarTask _task(DigestEntry entry, TaskType type) =>
      CalendarTask(plant: entry.plant, type: type, title: '', subtitle: '');

  Widget _section(IconData icon, MaterialColor color, String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Row(
        children: [
          Icon(icon, size: 20, color: context.accent(color)),
          const SizedBox(width: 8),
          Text(title, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: context.accent(color))),
        ],
      ),
    );
  }

  Widget _tile(DigestEntry entry, {Widget? trailing}) {
    final late = entry.daysLate;
    return ListTile(
      leading: _avatar(entry.plant),
      title: Text(entry.plant.displayName, style: const TextStyle(fontWeight: FontWeight.bold)),
      subtitle: Text(
        late == 0 ? "Prévu aujourd'hui" : "En retard de $late j",
        style: TextStyle(color: late > 0 ? context.accent(Colors.red) : context.muted),
      ),
      trailing: trailing ?? const Icon(Icons.chevron_right),
      onTap: () => _open(entry.plant),
    );
  }

  Widget _avatar(Plant plant) => CircleAvatar(
        backgroundColor: context.tintLight(Colors.green),
        backgroundImage: plant.photoPath != null
            ? ResizeImage(FileImage(PhotoStorage.file(plant.photoPath!)), width: 120)
            : null,
        child: plant.photoPath == null ? Icon(Icons.spa, color: Colors.green[300]) : null,
      );

  static String _capitalize(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}
