/*
* Écran détaillé pour une plante spécifique.
* Affiche les informations, le cycle de vie, les besoins actuels et l'environnement idéal.
* Permet d'accéder à l'album photo, à l'historique et à la gestion de la plante.
* Intègre un bouton flottant pour accéder rapidement au menu d'actions (arrosage, fertilisation, etc.).
*/

import '../common/photo_header.dart';
import '../common/sync_widgets.dart';
import '../../services/photo_storage.dart';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'package:intl/intl.dart'; 
import '../../models/plant.dart';
import '../../data/database_service.dart';
import '../../services/notification_service.dart';
import 'add_plant_screen.dart';
import 'history_screen.dart';
import 'doctor_plant_screen.dart';
import '../common/plant_action_menu.dart';
import '../common/plant_management_menu.dart';
import 'photo_gallery_screen.dart';
import '../../models/plant_event.dart';
import '../../services/encyclopedia_service.dart';
import '../../services/task_service.dart';
import '../../models/enums.dart';
import '../../models/plant_species_data.dart';
import '../../models/flowering.dart';
import 'encyclopedia_detail_screen.dart';
import '../../models/plant_status.dart';
import '../common/end_of_life_sheet.dart';
import '../common/task_done.dart';
import '../../services/task_actions.dart';

class PlantDetailScreen extends StatefulWidget {
  final Plant plant;

  const PlantDetailScreen({super.key, required this.plant});

  @override
  State<PlantDetailScreen> createState() => _PlantDetailScreenState();
}

class _PlantDetailScreenState extends State<PlantDetailScreen> with SyncReload {
  @override
  void onSyncData() => _reload();

  late Plant _plant;
  DateTime? _lastPruned; // Journal : pour la prochaine taille

  @override
  void initState() {
    super.initState();
    _plant = widget.plant; // On initialise avec la plante passée en paramètre
    _loadLastPruned();
  }

  Future<void> _loadLastPruned() async {
    try {
      final last = (await DatabaseService().getLastEventDates())[_plant.id]?['prune'];
      if (mounted) setState(() => _lastPruned = last);
    } catch (_) {}
  }

  /// « À faire » pendant la période, sinon le mois où elle commence.
  static String _careText(NextCare care) =>
      care.now ? "À faire" : DateFormat('MMM yyyy', 'fr_FR').format(care.date);

  // --- ACTIONS DU MENU ---
  Future<void> _openAlbum() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => PhotoGalleryScreen(plant: _plant)),
    );
    // La couverture a pu changer depuis l'album
    await _reload();
  }

  Future<void> _editPlant() async {
    // On ouvre l'écran d'ajout en mode "Édition"
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => AddPlantScreen(plantToEdit: _plant)),
    );

    // Au retour, on recharge les données fraiches depuis la BDD
    await _reload();
  }

  // Fin de vie : morte, donnée, culture terminée
  Future<void> _endOfLife({PlantStatus? initial}) async {
    final done = await showEndOfLifeSheet(context, _plant, initial: initial);
    if (!done) return;
    await _reload();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text("${_plant.displayName} rejoint tes souvenirs.")),
    );
  }

  // Annule une fin de vie (erreur de manipulation)
  Future<void> _restore() async {
    await DatabaseService().restorePlant(_plant.id);
    await _reload();
    try {
      await NotificationService().scheduleAllNotifications(_plant);
    } catch (_) {}
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text("${_plant.displayName} est de retour parmi tes plantes 🌱")),
    );
  }

  // Nouvelle culture de la même plante, au stade Graine (photos et journal restent ici)
  Future<void> _replant() async {
    final fresh = await DatabaseService().replant(_plant);
    try {
      await NotificationService().scheduleAllNotifications(fresh);
    } catch (_) {}
    if (!mounted) return;
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => PlantDetailScreen(plant: fresh)));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text("Nouvelle culture de ${fresh.displayName}, au stade Graine.")),
    );
  }

  // Bandeau d'une plante archivée : statut, date, note, durée
  Widget _buildArchivedBanner() {
    final status = _plant.status;
    final date = _plant.statusDate;
    final note = _plant.statusNote;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: status.color.withValues(alpha: 0.08),
        border: Border.all(color: status.color.withValues(alpha: 0.3)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(status.icon, color: context.accent(status.color)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  date == null ? status.label : "${status.label} le ${DateFormat('d MMMM yyyy', 'fr_FR').format(date)}",
                  style: TextStyle(fontWeight: FontWeight.bold, color: context.onTint(status.color)),
                ),
                if (date != null)
                  Text(durationText(_plant.dateAdded, date), style: TextStyle(color: context.muted, fontSize: 13)),
                if (note != null && note.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(note, style: const TextStyle(fontStyle: FontStyle.italic)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Taille tous les N ans (calendrier et résumé du jour)
  Future<void> _editPruneFrequency() async {
    final years = await showPruneFrequencyDialog(context, _plant.pruneEveryYears);
    if (years == null) return;
    await DatabaseService().setPruneEvery(_plant.id, years);
    await _reload();
    try {
      await NotificationService().rescheduleAll();
    } catch (_) {}
  }

  // Rappel de récolte (un olivier d'ornement, par exemple, n'est pas cueilli)
  Future<void> _setHarvest(bool on) async {
    await DatabaseService().updatePlant(_plant.copyWith(harvestOff: !on));
    await _reload();
    try {
      await NotificationService().rescheduleAll();
    } catch (_) {}
  }

  // Recharge la plante depuis la base (quel que soit son statut)
  Future<void> _reload() async {
    final updatedPlant = await DatabaseService().getPlant(_plant.id);
    if (!mounted || updatedPlant == null) return;

    setState(() {
      _plant = updatedPlant;
    });
    await _loadLastPruned(); // Une taille a pu être notée
  }

  Future<void> _deletePlant() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Supprimer ?"),
        content: Text("Voulez-vous vraiment dire au revoir à ${_plant.displayName} ?"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("Non")),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text("Oui, supprimer"),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await DatabaseService().deletePlant(_plant.id);
      await NotificationService().cancelAllNotifications(_plant);
      if (mounted) {
        Navigator.pop(context, true); // On revient à l'accueil en disant "J'ai changé qqchose"
      }
    }
  }

  String _waterFrequencyText() {
    final summer = _plant.seasonFrequency(winter: false);
    final winter = _plant.seasonFrequency(winter: true);
    final winterText = winter <= 0 ? "pas d'arrosage en hiver" : "tous les $winter jours en hiver";
    final origin = _plant.waterCustom ? " (fréquence ajustée pour cette plante)" : "";
    return "Tous les $summer jours en été, $winterText$origin.";
  }

  // --- WIDGETS D'AFFICHAGE (Helpers) ---

  /// Floraison près de la photo, pour les plantes qu'on cultive pour leurs
  /// fleurs ou leurs fruits (pas les arbres ni les plantes vertes).
  String? _flowering(PlantSpeciesData? data) {
    if (data == null || data.foliage == FoliageType.foliage) return null;
    return floweringSummary(data.floweringMonths, DateTime.now());
  }

  /// Espèce et lieu : sous la photo (téléphone) ou à côté (tablette, avec le
  /// nom en grand).
  Widget _identity({required bool wide}) {
    final place = (_plant.room != null && _plant.room!.isNotEmpty) ? "${_plant.location} - ${_plant.room}" : _plant.location;
    final data = EncyclopediaService().getData(_plant.species);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (wide) Text(_plant.displayName, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
        if (!wide || _plant.displayName != _plant.species)
          Text(_plant.species, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, fontStyle: FontStyle.italic)),
        if (wide && data != null && data.latin.isNotEmpty)
          Text(data.latin, style: TextStyle(fontSize: 16, fontStyle: FontStyle.italic, color: context.muted)),
        const SizedBox(height: 4),
        Row(
          children: [
            Icon(Icons.place, size: 16, color: context.muted),
            const SizedBox(width: 4),
            Flexible(child: Text(place, style: TextStyle(fontSize: 16, color: context.muted))),
          ],
        ),
        if (_flowering(data) != null) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(Icons.local_florist, size: 16, color: context.accent(Colors.pink)),
              const SizedBox(width: 4),
              Flexible(
                child: Text(_flowering(data)!,
                    style: TextStyle(fontSize: 15, color: context.accent(Colors.pink), fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ],
        if (wide) ...[
          const SizedBox(height: 12),
          Text("Chez toi depuis le ${DateFormat('d MMMM yyyy', 'fr_FR').format(_plant.dateAdded)}",
              style: TextStyle(fontSize: 14, color: context.muted)),
          if (data != null) ...[
            const SizedBox(height: 12),
            Text("${data.difficulty.label} · ${data.light.label}",
                style: TextStyle(fontSize: 15, color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w600)),
          ],
        ],
      ],
    );
  }

  Widget _buildInfoRow(IconData icon, String title, String? value) {
    if (value == null || value.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: Theme.of(context).colorScheme.primary, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontSize: 12, color: context.muted, fontWeight: FontWeight.bold)),
                Text(value, style: const TextStyle(fontSize: 15)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.2,
          color: Theme.of(context).colorScheme.secondary,
        ),
      ),
    );
  }

  // Widget pour visualiser et changer le stade
  Widget _buildLifecycleStepper() {
    // On n'affiche ça que pour le Potager
    if (_plant.location != 'Potager') return const SizedBox.shrink();

    int currentStep = 0;
    if (_plant.lifecycleStage == 'seedling') currentStep = 1;
    if (_plant.lifecycleStage == 'planted') currentStep = 2;
    if (_plant.status == PlantStatus.finished) currentStep = 3;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle("Cycle de vie"),
        
        // On utilise un simple Row avec des icônes colorées
        Container(
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            color: context.subtle,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _buildStepIcon('seed', Icons.grain, "Graine", currentStep >= 0, currentStep == 0),
              _buildArrow(),
              _buildStepIcon('seedling', Icons.spa, "Semis", currentStep >= 1, currentStep == 1),
              _buildArrow(),
              _buildStepIcon('planted', Icons.grass, "En terre", currentStep >= 2, currentStep == 2),
              _buildArrow(),
              _buildStepIcon('finished', Icons.agriculture, "Terminée", currentStep >= 3, currentStep == 3),
            ],
          ),
        ),
        
        // Bouton d'action pour avancer
        if (currentStep < 2 && !_plant.isArchived)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: ElevatedButton.icon(
              onPressed: _advanceLifecycle,
              icon: const Icon(Icons.arrow_forward),
              label: Text(currentStep == 0 ? "J'ai semé (Passer en Semis)" : "J'ai planté (Passer en Terre)"),
              style: ElevatedButton.styleFrom(
                backgroundColor: context.tint(Colors.green),
                foregroundColor: context.onTint(Colors.green),
              ),
            ),
          ),
        if (currentStep == 2 && !_plant.isArchived)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: ElevatedButton.icon(
              onPressed: () => _endOfLife(initial: PlantStatus.finished),
              icon: const Icon(Icons.agriculture),
              label: const Text("Culture terminée (arrachée)"),
              style: ElevatedButton.styleFrom(
                backgroundColor: context.tint(Colors.orange),
                foregroundColor: context.onTint(Colors.orange),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildStepIcon(String stage, IconData icon, String label, bool isReached, bool isCurrent) {
    return Column(
      children: [
        CircleAvatar(
          backgroundColor: isReached ? (isCurrent ? Colors.green : context.tint(Colors.green)) : context.subtle,
          radius: 20,
          child: Icon(icon, color: isReached ? Colors.white : context.muted, size: 20),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
            color: isCurrent ? context.colors.onSurface : context.muted,
          ),
        ),
      ],
    );
  }

  Widget _buildArrow() {
    return Icon(Icons.chevron_right, color: context.muted, size: 20);
  }

  // Action pour avancer d'une étape
  Future<void> _advanceLifecycle() async {
    String nextStage = 'planted';
    if (_plant.lifecycleStage == 'seed') nextStage = 'seedling';
    
    // Mise à jour BDD
    final db = DatabaseService();
    // Il nous faut une méthode updatePlantStage ou on update toute la plante
    // Pour faire simple et propre, on update toute la plante en changeant juste le champ
    
    // Copie de la plante avec nouveau stade
    final updatedPlant = _plant.copyWith(lifecycleStage: nextStage);

    await db.updatePlant(updatedPlant);
    
    // On logue l'événement dans l'historique
    // ex: "Semis effectué" ou "Mise en terre"
    String eventType = nextStage == 'seedling' ? 'sow' : 'planting';
    await db.logEvent(PlantEvent(
      plantId: _plant.id,
      type: eventType,
      date: DateTime.now(),
      note: "Changement de stade : $nextStage",
    ));

    setState(() {
      _plant = updatedPlant;
    });
    
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Stade mis à jour ! 🌱")));
  }

  @override
  Widget build(BuildContext context) {
    // Calculs pour l'affichage
    String nextWaterText;
    if (_plant.effectiveWaterFrequency <= 0) {
      nextWaterText = "Repos";
    } else {
      nextWaterText = DateFormat('dd/MM', 'fr_FR').format(_plant.nextWateringDate);
    }
    // Même calcul que le calendrier : jamais une date passée
    final today = DateTime.now();
    final fertilizer = TaskService.nextFertilizer(_plant, today);
    final repot = TaskService.nextRepot(_plant, today);
    final prune = TaskService.nextPrune(_plant, today, _lastPruned);
    final speciesData = EncyclopediaService().getData(_plant.species);

    final photoFile = _plant.photoPath == null ? null : PhotoStorage.file(_plant.photoPath!);
    return Scaffold(
      body: FutureBuilder<double?>(
        future: PhotoAspect.of(photoFile),
        initialData: PhotoAspect.cached(photoFile),
        builder: (context, aspect) => CustomScrollView(
        slivers: [
          // 1. LA PHOTO : en grand sur téléphone, à gauche des infos sur tablette
          ...photoHeaderSlivers(
            context,
            title: _plant.displayName,
            aspect: aspect.data,
            background: context.barBg,
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 8.0),
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.black.withValues(alpha: 0.3), // Fond sombre semi-transparent
                  ),
                  child: IconButton(
                    icon: const Icon(Icons.more_vert, color: Colors.white), // Icône blanche forcée
                    tooltip: "Gérer la plante",
                    onPressed: () {
                      showModalBottomSheet(
                        context: context,
                        builder: (ctx) => PlantManagementMenu(
                          plant: _plant,
                          onEdit: _editPlant,
                          onDelete: _deletePlant,
                          onHistory: () {
                             Navigator.push(context, MaterialPageRoute(builder: (context) => HistoryScreen(plant: _plant)));
                          },
                          onEncyclopedia: () {
                            final data = EncyclopediaService().getData(_plant.species);
                            if (data != null) {
                              Navigator.push(context, MaterialPageRoute(builder: (_) => EncyclopediaDetailScreen(data: data)));
                            } else {
                              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Pas de fiche trouvée pour cette espèce.")));
                            }
                          },
                          onAlbum: _openAlbum,
                          onDoctor: () async {
                            await Navigator.push(context, MaterialPageRoute(builder: (_) => DoctorPlantScreen(plant: _plant)));
                          },
                          onEndOfLife: _endOfLife,
                          onRestore: _restore,
                          onReplant: _replant,
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
            leading: Padding(
              padding: const EdgeInsets.all(8.0),
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.black.withValues(alpha: 0.3),
                ),
                child: IconButton(
                  icon: const Icon(Icons.arrow_back, color: Colors.white),
                  onPressed: () => Navigator.pop(context),
                ),
              ),
            ),
            photo: Hero(
              tag: _plant.id, // L'animation Hero !
              child: GestureDetector(
                onTap: _openAlbum, // Toucher la photo ouvre l'album
                child: _plant.photoPath != null
                    ? Image.file(PhotoStorage.file(_plant.photoPath!), fit: BoxFit.cover)
                    : Container(color: context.subtle, child: Icon(Icons.spa, size: 80, color: context.faint)),
              ),
            ),
            side: _identity(wide: true),
          ),

          // 2. LE CONTENU
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Identité (sur tablette, elle est à côté de la photo)
                  if (!isWideLayout(context)) _identity(wide: false),
                  
                  const Divider(height: 32),

                  if (_plant.isArchived) _buildArchivedBanner(),

                  // CYCLE DE VIE
                  _buildLifecycleStepper(),
                  const SizedBox(height: 16),

                  // BESOINS ACTUELS
                  if (_plant.lifecycleStage != 'seed' && !_plant.isArchived)
                     _buildSectionTitle("Besoins actuels"),

                  // PLANNING (Prochaines actions)
                  if (!_plant.isArchived)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      Expanded(child: Opacity(
                        opacity: _plant.lifecycleStage == 'seed' ? 0.3 : 1.0, // <--- Grisé
                        child: _StatusBadge(
                          label: "Arrosage",
                          date: nextWaterText,
                          icon: Icons.water_drop,
                          color: context.tint(Colors.blue),
                        ),
                      )),
                      
                      if (fertilizer != null)
                        Expanded(child: Opacity(
                          opacity: _plant.lifecycleStage == 'seed' ? 0.3 : 1.0, // <--- Grisé
                          child: _StatusBadge(
                            label: "Engrais",
                            date: _careText(fertilizer),
                            icon: Icons.science,
                            color: context.tint(Colors.purple),
                          ),
                        )),
                        
                      if (repot != null)
                        Expanded(child: _StatusBadge(
                          label: "Rempotage",
                          date: _careText(repot),
                          icon: Icons.change_circle,
                          color: context.tint(Colors.orange),
                        )),
                      if (prune != null && _plant.lifecycleStage != 'seed')
                        Expanded(child: _StatusBadge(
                          label: "Taille",
                          date: _careText(prune),
                          icon: Icons.content_cut,
                          color: context.tint(Colors.green),
                        )),
                    ],
                  ),

                  // ENVIRONNEMENT
                  _buildSectionTitle("Environnement Idéal"),
                  Card(
                    elevation: 0,
                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.05),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        children: [
                          if (speciesData != null)
                            _buildInfoRow(Icons.signal_cellular_alt, "Difficulté d'entretien",
                                "${speciesData.difficulty.label} — ${speciesData.difficulty.hint}"),
                          _buildInfoRow(Icons.wb_sunny, "Lumière", speciesData?.light.label ?? "Non renseigné"),
                          _buildInfoRow(Icons.thermostat, "Rusticité", speciesData?.temperature.label ?? "Non renseigné"),
                          _buildInfoRow(Icons.water, "Humidité", speciesData?.humidity.label ?? "Non renseigné"),
                          _buildInfoRow(Icons.pets, "Toxicité", speciesData?.toxicity.label ?? "Non renseigné"),
                        ],
                      ),
                    ),
                  ),

                  // ENTRETIEN
                  _buildSectionTitle("Soins & Entretien"),
                  _buildInfoRow(Icons.water_drop, "Arrosage", _waterFrequencyText()),
                  if (speciesData != null && speciesData.fertilizeFreq > 0)
                    _buildInfoRow(Icons.science, "Engrais",
                        "Tous les ${speciesData.fertilizeFreq} jours pendant la saison de croissance"),
                  _buildInfoRow(Icons.grass, "Terre", speciesData == null ? "Non renseigné" : soilText(speciesData)),
                  _buildInfoRow(Icons.content_cut, "Taille", speciesData?.pruningInfo ?? "Non renseigné"),
                  if ((speciesData?.pruningMonths.isNotEmpty ?? false) && !_plant.isArchived)
                    ListTile(
                      contentPadding: const EdgeInsets.only(left: 32),
                      dense: true,
                      title: const Text("Fréquence de taille"),
                      subtitle: Text(pruneFrequencies[_plant.pruneEveryYears] ?? "Tous les ${_plant.pruneEveryYears} ans"),
                      trailing: const Icon(Icons.edit, size: 18),
                      onTap: _editPruneFrequency,
                    ),
                  if ((speciesData?.harvestMonths.isNotEmpty ?? false) &&
                      !_plant.isArchived &&
                      _plant.lifecycleStage == 'planted')
                    SwitchListTile(
                      contentPadding: const EdgeInsets.only(left: 32),
                      dense: true,
                      title: const Text("Rappel de récolte"),
                      subtitle: Text(_plant.harvestOff ? "Pas de rappel" : "Pendant la période de récolte"),
                      value: !_plant.harvestOff,
                      onChanged: _setHarvest,
                    ),
                  _buildInfoRow(Icons.volunteer_activism, "Conseils de soin", speciesData?.careInfo ?? "Non renseigné"),
                  _buildInfoRow(Icons.info_outline, "Informations générales", speciesData?.generalInfo ?? "Non renseigné"),
                  
                  const SizedBox(height: 50), // Marge en bas
                ],
              ),
            ),
          ),
        ],
      ),
      ),
      
      // Petit bouton flottant pour valider l'arrosage rapidement
      // Plus de soins pour une plante archivée
      floatingActionButton: _plant.isArchived ? null : FloatingActionButton.extended(
        onPressed: () {
          showModalBottomSheet(
            context: context,
            builder: (ctx) => PlantActionMenu(
              plant: _plant,
              onSuccess: () async {
                // Rafraichissement
                await _reload();
              },
            ),
          );
        },
        // Un Label bien explicite pour ta maman
        label: const Text("Prendre soin...", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        icon: const Icon(Icons.volunteer_activism), // Une icône "main qui donne" ou un coeur
        elevation: 4,
      ),
    );
  }
}

// Petit widget interne pour les badges ronds (Planning)
class _StatusBadge extends StatelessWidget {
  final String label;
  final String date;
  final IconData icon;
  final Color color;

  const _StatusBadge({
    required this.label,
    required this.date,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: context.muted, size: 24),
          ),
          const SizedBox(height: 8),
          // Réduit plutôt que couper quand 4 pastilles se partagent la ligne
          FittedBox(fit: BoxFit.scaleDown, child: Text(label, style: TextStyle(fontSize: 12, color: context.muted))),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(date, style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}

/// « Après 2 ans et 3 mois avec toi », « après 5 mois », « après 12 jours ».
String durationText(DateTime from, DateTime to) {
  var months = (to.year - from.year) * 12 + to.month - from.month;
  if (to.day < from.day) months--;
  if (months <= 0) {
    final days = to.difference(from).inDays;
    return days <= 1 ? "le jour même de son arrivée" : "après $days jours avec toi";
  }
  final years = months ~/ 12;
  final rest = months % 12;
  final y = years == 0 ? "" : (years == 1 ? "1 an" : "$years ans");
  final m = rest == 0 ? "" : "$rest mois";
  return "après ${[y, m].where((e) => e.isNotEmpty).join(' et ')} avec toi";
}
