/*
* Page d'accueil : les plantes par emplacement (Intérieur, Extérieur, Potager),
* avec recherche, tri et filtres.
* Le tri choisi est mémorisé ; les filtres sont propres à chaque onglet.
*/

import '../common/holiday_banner.dart';
import '../common/sync_widgets.dart';
import '../../services/sync/sync_controller.dart';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../data/database_service.dart';
import '../../models/plant.dart';
import '../../services/notification_service.dart';
import '../../services/photo_storage.dart';
import '../../services/plant_list_query.dart';
import '../common/main_drawer.dart';
import 'add_plant_screen.dart';
import 'detail_pager.dart';
import 'settings_screen.dart';

const _locations = ['Intérieur', 'Extérieur', 'Potager'];

/// Ferme le clavier et retire le curseur de la recherche. À appeler avant d'ouvrir un autre
/// écran : sinon, au retour, Flutter remet le curseur dans la recherche et rouvre le clavier.
void _hideKeyboard() => FocusManager.instance.primaryFocus?.unfocus();
const _sortPrefKey = 'home_sort';

class MyPlantsScreen extends StatefulWidget {
  const MyPlantsScreen({super.key});

  @override
  State<MyPlantsScreen> createState() => _MyPlantsScreenState();
}

class _MyPlantsScreenState extends State<MyPlantsScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabController = TabController(length: _locations.length, vsync: this);
  int _refreshTrigger = 0;
  PlantSort _sort = PlantSort.thirst;
  // Filtres de chaque onglet (gardés quand on change d'onglet ou qu'on ajoute une plante)
  final Map<String, PlantFilter> _filters = {for (final l in _locations) l: const PlantFilter()};

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      if (mounted) setState(() => _sort = PlantSort.fromName(prefs.getString(_sortPrefKey)));
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _setSort(PlantSort sort) async {
    setState(() => _sort = sort);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sortPrefKey, sort.name);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: const MainDrawer(currentIndex: 0),
      onDrawerChanged: (_) => _hideKeyboard(),
      appBar: AppBar(
        title: const Text("Sève"),
        centerTitle: true,
        backgroundColor: context.barBg,
        foregroundColor: context.onBar,
        actions: [
          PopupMenuButton<PlantSort>(
            icon: const Icon(Icons.sort),
            tooltip: "Trier",
            onOpened: _hideKeyboard,
            onSelected: _setSort,
            itemBuilder: (_) => [
              for (final sort in PlantSort.values)
                CheckedPopupMenuItem(value: sort, checked: sort == _sort, child: Text(sort.label)),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () {
              _hideKeyboard();
              Navigator.push(context, MaterialPageRoute(builder: (context) => const SettingsScreen()));
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: context.onBar,
          labelColor: context.onBar,
          unselectedLabelColor: context.onBar.withValues(alpha: 0.7),
          tabs: const [
            Tab(icon: Icon(Icons.home), text: "Intérieur"),
            Tab(icon: Icon(Icons.park), text: "Extérieur"),
            Tab(icon: Icon(Icons.local_florist), text: "Potager"),
          ],
        ),
      ),
      body: Column(
        children: [
          // Vacances : dates, pause des rappels, « Tout remettre au vert » au retour
          HolidayBanner(onChanged: () => setState(() => _refreshTrigger++)),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                for (final location in _locations)
                  _PlantList(
                    key: ValueKey("${location}_$_refreshTrigger"),
                    location: location,
                    sort: _sort,
                    filter: _filters[location]!,
                    onFilterChanged: (f) => setState(() => _filters[location] = f),
                  ),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          _hideKeyboard();
          final result = await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => AddPlantScreen(initialLocation: _locations[_tabController.index]),
            ),
          );
          if (result == true) setState(() => _refreshTrigger++);
        },
        label: const Text("Ajouter une plante"),
        icon: const Icon(Icons.add),
        backgroundColor: Theme.of(context).colorScheme.secondary,
        // En clair, le rose pâle garde le texte par défaut ; en sombre, celui du schéma
        foregroundColor: context.isDark ? Theme.of(context).colorScheme.onSecondary : null,
      ),
    );
  }
}

// Liste d'un onglet
class _PlantList extends StatefulWidget {
  final String location;
  final PlantSort sort;
  final PlantFilter filter;
  final ValueChanged<PlantFilter> onFilterChanged;

  const _PlantList({
    super.key,
    required this.location,
    required this.sort,
    required this.filter,
    required this.onFilterChanged,
  });

  @override
  State<_PlantList> createState() => _PlantListState();
}

class _PlantListState extends State<_PlantList> with AutomaticKeepAliveClientMixin, SyncReload {
  @override
  void onSyncData() => _load();

  late final TextEditingController _search = TextEditingController(text: widget.filter.query);
  List<Plant>? _plants;
  List<Plant> _shown = const [];

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  // Tirer vers le bas : synchro (si activée), puis relecture
  Future<void> _syncAndLoad() async {
    await SyncController.instance.syncNow();
    await _load();
  }

  Future<void> _load() async {
    final all = await DatabaseService().getPlants();
    if (!mounted) return;
    setState(() => _plants = all.where((p) => p.location == widget.location).toList());
  }

  PlantFilter get _filter => widget.filter;
  void _update(PlantFilter f) => widget.onFilterChanged(f);

  void _clearFilters() {
    _search.clear();
    _update(const PlantFilter());
  }

  Future<void> _waterPlant(Plant plant) async {
    await DatabaseService().updatePlantWatering(plant.id);

    final updated = await DatabaseService().getPlant(plant.id);
    if (updated != null) await NotificationService().scheduleAllNotifications(updated);
    await _load();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("${plant.displayName} a été arrosée ! 💧"),
          backgroundColor: Theme.of(context).colorScheme.secondary,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final all = _plants;
    if (all == null) return const Center(child: CircularProgressIndicator());

    if (all.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.spa_outlined, size: 64, color: context.subtle),
            const SizedBox(height: 16),
            Text("Aucune plante en ${widget.location}", style: TextStyle(color: context.faint)),
          ],
        ),
      );
    }

    final plants = applyQuery(all, _filter, widget.sort);

    return Column(
      children: [
        _buildSearchBar(all),
        if (_filter.isActive)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
            child: Row(
              children: [
                Text("${plants.length} sur ${all.length}", style: TextStyle(color: context.muted, fontSize: 13)),
                const Spacer(),
                TextButton(onPressed: _clearFilters, child: const Text("Tout afficher")),
              ],
            ),
          ),
        Expanded(
          child: plants.isEmpty
              ? Center(
                  child: Text("Aucune plante ne correspond.", style: TextStyle(color: context.faint)),
                )
              : RefreshIndicator(onRefresh: _syncAndLoad, child: _buildList(plants)),
        ),
      ],
    );
  }

  Widget _buildSearchBar(List<Plant> all) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
      child: Row(
        children: [
          Expanded(child: _buildSearchField()),
          _buildFilterButton(all),
        ],
      ),
    );
  }

  Widget _buildSearchField() {
    return TextField(
        controller: _search,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: "Rechercher (nom, espèce, pièce)",
          prefixIcon: const Icon(Icons.search),
          suffixIcon: _search.text.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    _search.clear();
                    _update(_filter.copyWith(query: ''));
                  },
                ),
          isDense: true,
          filled: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
        ),
        onChanged: (text) => _update(_filter.copyWith(query: text)),
        onTapOutside: (_) => _hideKeyboard(),
        onSubmitted: (_) => _hideKeyboard(),
    );
  }

  // Menu « Filtrer » : à arroser, étape (potager), pièce / zone. Un choix par catégorie.
  Widget _buildFilterButton(List<Plant> all) {
    final rooms = roomsIn(all);
    final thirsty = all.where(isThirsty).length;
    final active = (_filter.onlyThirsty ? 1 : 0) + _filter.rooms.length + _filter.stages.length;
    final potager = widget.location == 'Potager';

    PopupMenuItem<String> header(String text) => PopupMenuItem<String>(
          enabled: false,
          height: 32,
          child: Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: context.muted)),
        );
    PopupMenuItem<String> choice(String value, String label, bool checked) =>
        CheckedPopupMenuItem<String>(value: value, checked: checked, child: Text(label));

    return PopupMenuButton<String>(
      tooltip: "Filtrer",
      onOpened: _hideKeyboard,
      icon: Badge(
        isLabelVisible: active > 0,
        label: Text('$active'),
        child: Icon(Icons.filter_list, color: active > 0 ? Theme.of(context).colorScheme.primary : null),
      ),
      onSelected: (value) {
        if (value == 'clear') return _clearFilters();
        if (value == 'thirsty') return _update(_filter.copyWith(onlyThirsty: !_filter.onlyThirsty));
        if (value.startsWith('stage:')) {
          final stage = value.substring(6);
          return _update(_filter.copyWith(stages: stage.isEmpty ? {} : {stage}));
        }
        if (value.startsWith('room:')) {
          final room = value.substring(5);
          return _update(_filter.copyWith(rooms: room.isEmpty ? {} : {room}));
        }
      },
      itemBuilder: (_) => [
        choice('thirsty', "À arroser seulement ($thirsty)", _filter.onlyThirsty),
        if (potager) ...[
          const PopupMenuDivider(),
          header("ÉTAPE"),
          choice('stage:', "Toutes", _filter.stages.isEmpty),
          for (final stage in potagerStages.entries)
            choice('stage:${stage.key}', stage.value, _filter.stages.contains(stage.key)),
        ],
        // Une seule pièce : le filtre ne servirait à rien
        if (rooms.length > 1) ...[
          const PopupMenuDivider(),
          header(potager ? "ZONE" : "PIÈCE / ZONE"),
          choice('room:', "Toutes", _filter.rooms.isEmpty),
          for (final room in rooms) choice('room:$room', room, _filter.rooms.contains(room)),
        ],
        if (_filter.isActive) ...[
          const PopupMenuDivider(),
          const PopupMenuItem<String>(value: 'clear', child: Text("Tout afficher")),
        ],
      ],
    );
  }

  Widget _buildList(List<Plant> plants) {
    _shown = plants; // Pour passer d'une fiche à la voisine dans le même ordre
    // En tri par pièce, on intercale un titre à chaque nouvelle pièce
    final items = <Object>[];
    String? currentRoom;
    for (final plant in plants) {
      if (widget.sort == PlantSort.room && roomOf(plant) != currentRoom) {
        currentRoom = roomOf(plant);
        items.add(currentRoom);
      }
      items.add(plant);
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, // Faire défiler ferme le clavier
      padding: const EdgeInsets.only(bottom: 88), // Place pour le bouton « Ajouter »
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        if (item is String) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
            child: Text(
              item,
              style: TextStyle(fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary),
            ),
          );
        }
        return _buildCard(item as Plant);
      },
    );
  }

  Widget _buildCard(Plant plant) {
    final days = plant.daysUntilWatering;
    final tracked = wateringTracked(plant);
    final status = wateringLabel(plant);
    final thirsty = isThirsty(plant);

    final details = <String>[
      if (widget.sort != PlantSort.room) roomOf(plant) == noRoomLabel ? '' : roomOf(plant),
      if (widget.location == 'Potager') potagerStages[plant.lifecycleStage] ?? '',
      if (plant.name.isNotEmpty && plant.species.isNotEmpty) plant.species,
    ].where((s) => s.isNotEmpty).join(' · ');

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        leading: Hero(
          tag: plant.id,
          child: CircleAvatar(
            radius: 25,
            backgroundColor: context.tintLight(Colors.green),
            backgroundImage: plant.photoPath != null
                ? ResizeImage(FileImage(PhotoStorage.file(plant.photoPath!)), width: 150)
                : null,
            child: plant.photoPath == null ? Icon(Icons.spa, color: Colors.green[300]) : null,
          ),
        ),
        title: Text(plant.displayName, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (details.isNotEmpty)
              Text(details, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.muted)),
            if (status != null)
              Text(
                status,
                style: TextStyle(
                  fontSize: 12,
                  color: thirsty ? Theme.of(context).colorScheme.primary : context.faint,
                  fontWeight: thirsty ? FontWeight.bold : FontWeight.normal,
                ),
              ),
          ],
        ),
        trailing: tracked
            ? IconButton(
                icon: Icon(
                  days <= 0 ? Icons.water_drop : Icons.check_circle_outline,
                  color: days <= 0 ? Theme.of(context).colorScheme.primary : context.muted,
                  size: 32,
                ),
                tooltip: "Arroser",
                onPressed: () => _waterPlant(plant),
              )
            : Icon(Icons.nature, color: context.muted),
        onTap: () async {
          _hideKeyboard();
          await Navigator.push(
            context,
            plantPagerRoute(_shown, plant),
          );
          await _load(); // La plante a pu changer (ou être supprimée)
        },
      ),
    );
  }
}
