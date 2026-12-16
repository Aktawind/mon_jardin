/*
* Page d'accueil : les plantes par emplacement (Intérieur, Extérieur, Potager),
* avec recherche, tri et filtres.
* Le tri choisi est mémorisé ; les filtres sont propres à chaque onglet.
*/

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../data/database_service.dart';
import '../../models/plant.dart';
import '../../services/notification_service.dart';
import '../../services/photo_storage.dart';
import '../../services/plant_list_query.dart';
import '../common/main_drawer.dart';
import 'add_plant_screen.dart';
import 'plant_detail_screen.dart';
import 'settings_screen.dart';

const _locations = ['Intérieur', 'Extérieur', 'Potager'];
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
      appBar: AppBar(
        title: const Text("Sève"),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Colors.white,
        actions: [
          PopupMenuButton<PlantSort>(
            icon: const Icon(Icons.sort),
            tooltip: "Trier",
            onSelected: _setSort,
            itemBuilder: (_) => [
              for (final sort in PlantSort.values)
                CheckedPopupMenuItem(value: sort, checked: sort == _sort, child: Text(sort.label)),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () {
              Navigator.push(context, MaterialPageRoute(builder: (context) => const SettingsScreen()));
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: const [
            Tab(icon: Icon(Icons.home), text: "Intérieur"),
            Tab(icon: Icon(Icons.park), text: "Extérieur"),
            Tab(icon: Icon(Icons.local_florist), text: "Potager"),
          ],
        ),
      ),
      body: TabBarView(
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
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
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

class _PlantListState extends State<_PlantList> with AutomaticKeepAliveClientMixin {
  late final TextEditingController _search = TextEditingController(text: widget.filter.query);
  List<Plant>? _plants;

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

  Set<T> _toggle<T>(Set<T> set, T value) =>
      set.contains(value) ? (Set.of(set)..remove(value)) : {...set, value};

  Future<void> _waterPlant(Plant plant) async {
    await DatabaseService().updatePlantWatering(plant.id);

    final plants = await DatabaseService().getPlants();
    final updated = plants.firstWhere((p) => p.id == plant.id);
    await NotificationService().scheduleAllNotifications(updated);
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
            Icon(Icons.spa_outlined, size: 64, color: Colors.grey[300]),
            const SizedBox(height: 16),
            Text("Aucune plante en ${widget.location}", style: TextStyle(color: Colors.grey[500])),
          ],
        ),
      );
    }

    final plants = applyQuery(all, _filter, widget.sort);

    return Column(
      children: [
        _buildSearchBar(),
        _buildChips(all),
        if (_filter.isActive)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
            child: Row(
              children: [
                Text("${plants.length} sur ${all.length}", style: TextStyle(color: Colors.grey[600], fontSize: 13)),
                const Spacer(),
                TextButton(onPressed: _clearFilters, child: const Text("Tout afficher")),
              ],
            ),
          ),
        Expanded(
          child: plants.isEmpty
              ? Center(
                  child: Text("Aucune plante ne correspond.", style: TextStyle(color: Colors.grey[500])),
                )
              : RefreshIndicator(onRefresh: _load, child: _buildList(plants)),
        ),
      ],
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: TextField(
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
      ),
    );
  }

  Widget _buildChips(List<Plant> all) {
    final rooms = roomsIn(all);
    final thirsty = all.where(isThirsty).length;
    final chips = <Widget>[
      FilterChip(
        avatar: const Icon(Icons.water_drop, size: 18),
        label: Text("À arroser ($thirsty)"),
        selected: _filter.onlyThirsty,
        onSelected: (v) => _update(_filter.copyWith(onlyThirsty: v)),
      ),
      if (widget.location == 'Potager')
        for (final stage in potagerStages.entries)
          FilterChip(
            label: Text(stage.value),
            selected: _filter.stages.contains(stage.key),
            onSelected: (_) => _update(_filter.copyWith(stages: _toggle(_filter.stages, stage.key))),
          ),
      // Une seule pièce : le filtre ne servirait à rien
      if (rooms.length > 1)
        for (final room in rooms)
          FilterChip(
            label: Text(room),
            selected: _filter.rooms.contains(room),
            onSelected: (_) => _update(_filter.copyWith(rooms: _toggle(_filter.rooms, room))),
          ),
    ];

    return SizedBox(
      height: 48,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        itemCount: chips.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) => chips[i],
      ),
    );
  }

  Widget _buildList(List<Plant> plants) {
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
            backgroundColor: Colors.green[50],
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
              Text(details, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.grey[600])),
            if (status != null)
              Text(
                status,
                style: TextStyle(
                  fontSize: 12,
                  color: thirsty ? Theme.of(context).colorScheme.primary : Colors.grey[500],
                  fontWeight: thirsty ? FontWeight.bold : FontWeight.normal,
                ),
              ),
          ],
        ),
        trailing: tracked
            ? IconButton(
                icon: Icon(
                  days <= 0 ? Icons.water_drop : Icons.check_circle_outline,
                  color: days <= 0 ? Theme.of(context).colorScheme.primary : Colors.grey,
                  size: 32,
                ),
                tooltip: "Arroser",
                onPressed: () => _waterPlant(plant),
              )
            : const Icon(Icons.nature, color: Colors.grey),
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => PlantDetailScreen(plant: plant)),
          );
          await _load(); // La plante a pu changer (ou être supprimée)
        },
      ),
    );
  }
}
