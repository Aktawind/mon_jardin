/*
* Écran de détail de la fiche encyclopédique d'une espèce végétale.
* Affiche les informations détaillées issues de la base de données encyclopédique.
* Permet d'ajouter la plante au jardin depuis cette fiche.
* Utilise le modèle PlantSpeciesData pour structurer les données.
*/

import '../common/photo_header.dart';
import '../../services/encyclopedia_photos.dart';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../../models/plant_species_data.dart';
import '../../models/enums.dart'; // Pour les labels
import 'add_plant_screen.dart'; // Pour le bouton ajouter
import '../common/ui_helpers.dart';

class EncyclopediaDetailScreen extends StatelessWidget {
  final PlantSpeciesData data;

  const EncyclopediaDetailScreen({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    bool hasCalendarData =
        data.sowingMonths.isNotEmpty ||
        data.plantingMonths.isNotEmpty ||
        data.harvestMonths.isNotEmpty ||
        data.floweringMonths.isNotEmpty ||
        data.pruningMonths.isNotEmpty ||
        data.repottingMonths.isNotEmpty;

    return Scaffold(
      backgroundColor: context.tintLight(Colors.green), // Fond légèrement coloré pour distinguer
      body: FutureBuilder<EncyclopediaPhoto?>(
        future: EncyclopediaPhotos.instance.photoFor(data),
        initialData: EncyclopediaPhotos.instance.cached(data),
        builder: (context, snapshot) {
          final photo = snapshot.data;
          final file = photo?.file;
          return FutureBuilder<double?>(
            future: PhotoAspect.of(file),
            initialData: PhotoAspect.cached(file),
            builder: (context, aspect) => CustomScrollView(
              slivers: [
                // La photo : en grand sur téléphone, à gauche des infos sur tablette
                ...photoHeaderSlivers(
                  context,
                  title: data.species,
                  aspect: aspect.data,
                  background: context.barBg,
                  photo: photo != null
                      ? Image.file(photo.file, fit: BoxFit.cover)
                      : Container(
                          color: context.barBg,
                          child: Icon(getPlantIcon(data), size: 80, color: Colors.white.withValues(alpha: 0.5)),
                        ),
                  side: _identity(context, photo, wide: true),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 80),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!isWideLayout(context)) _identity(context, photo, wide: false),
                        const SizedBox(height: 16),
                        Divider(color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.3)),
                        const SizedBox(height: 16),

                        // 1. CARTE D'IDENTITÉ
                        _buildSectionTitle("Identité"),
                        Card(
                          child: Column(
                            children: [
                              _buildRow(Icons.category, "Catégorie", _catToString(data.category)),
                              _buildRow(Icons.loop, "Cycle de vie", _cycleToString(data.cycle)),
                              _buildRow(
                                Icons.signal_cellular_alt,
                                "Difficulté",
                                "${data.difficulty.label} — ${data.difficulty.hint}",
                              ),
                              if (data.foliage != null) _buildRow(Icons.palette, "Esthétique", data.foliage!.label),
                            ],
                          ),
                        ),

                        // 2. BESOINS VITAUX
                        _buildSectionTitle("Besoins & Environnement"),
                        Card(
                          child: Column(
                            children: [
                              _buildRow(Icons.wb_sunny, "Lumière", data.light.label),
                              _buildRow(Icons.thermostat, "Rusticité (Hiver)", data.temperature.label),
                              _buildRow(
                                Icons.water_drop,
                                "Besoin en eau",
                                _waterNeedToString(data.waterSummer),
                              ), // Logique simple
                              _buildRow(Icons.science, "Engrais", _fertilizerToString(data.fertilizeFreq)),
                              _buildRow(Icons.water, "Humidité air", data.humidity.label),
                              _buildRow(Icons.grass, "Terre", soilText(data)),
                            ],
                          ),
                        ),

                        // 3. CALENDRIER THEORIQUE
                        if (hasCalendarData) ...[
                          _buildSectionTitle("Calendrier"),
                          Card(
                            child: Column(
                              children: [
                                if (data.sowingMonths.isNotEmpty)
                                  _buildCalendarRow(Icons.grain, "Semis", data.sowingMonths),
                                if (data.plantingMonths.isNotEmpty)
                                  _buildCalendarRow(Icons.agriculture, "Plantation", data.plantingMonths),
                                if (data.harvestMonths.isNotEmpty)
                                  _buildCalendarRow(Icons.shopping_basket, "Récolte", data.harvestMonths),
                                if (data.floweringMonths.isNotEmpty)
                                  _buildCalendarRow(Icons.local_florist, "Floraison", data.floweringMonths),
                                if (data.pruningMonths.isNotEmpty)
                                  _buildCalendarRow(Icons.content_cut, "Taille", data.pruningMonths),
                                if (data.repottingMonths.isNotEmpty)
                                  _buildCalendarRow(Icons.change_circle, "Rempotage", data.repottingMonths),
                              ],
                            ),
                          ),
                        ],

                        // 4. INFOS SUPPLEMENTAIRES
                        _buildSectionTitle("Bon à savoir"),
                        Card(
                          child: Column(
                            children: [
                              _buildRow(Icons.pets, "Toxicité", data.toxicity.label),
                              if (data.pruningInfo.isNotEmpty)
                                _buildRow(Icons.info_outline, "Entretien", data.pruningInfo),
                              if (data.careInfo.isNotEmpty) _buildRow(Icons.local_hospital, "Soins", data.careInfo),
                              if (data.generalInfo.isNotEmpty)
                                _buildRow(Icons.menu_book, "Généralités", data.generalInfo),
                            ],
                          ),
                        ),

                        const SizedBox(height: 80), // Espace pour le FAB
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  AddPlantScreen(initialLocation: _catToString(data.category), preSelectedSpecies: data.species),
            ),
          );
        },
        label: const Text("Ajouter à mon jardin"),
        icon: const Icon(Icons.add),
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Theme.of(context).colorScheme.onPrimary,
      ),
    );
  }

  // --- HELPERS ---

  Widget _buildSectionTitle(String title) {
    return Builder(
      builder: (context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
        child: Text(
          title.toUpperCase(),
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: context.onTint(Colors.green),
            letterSpacing: 1.1,
          ),
        ),
      ),
    );
  }

  /// Nom latin, autres noms et crédit photo : sous la photo (téléphone) ou à
  /// côté (tablette, avec le nom en grand).
  Widget _identity(BuildContext context, EncyclopediaPhoto? photo, {required bool wide}) {
    final align = wide ? TextAlign.start : TextAlign.center;
    final cross = wide ? CrossAxisAlignment.start : CrossAxisAlignment.center;
    final others = _otherNames(data);
    return Column(
      crossAxisAlignment: cross,
      children: [
        if (!wide && photo != null)
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              'Photo : ${photo.credit}',
              style: TextStyle(fontSize: 11, color: context.muted),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        if (wide) Text(data.species, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
        if (data.latin.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              data.latin,
              textAlign: align,
              style: TextStyle(fontSize: 18, fontStyle: FontStyle.italic, color: context.muted),
            ),
          ),
        if (others.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Aussi appelé : ${others.join(', ')}',
              textAlign: align,
              style: TextStyle(fontSize: 13, color: context.muted),
            ),
          ),
        if (wide) ...[
          const SizedBox(height: 16),
          Text(
            '${_catToString(data.category)} · ${data.difficulty.label}',
            style: TextStyle(fontSize: 15, color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text('${data.light.label} · ${data.temperature.label}', style: TextStyle(fontSize: 14, color: context.muted)),
          if (photo != null) ...[
            const SizedBox(height: 16),
            Text('Photo : ${photo.credit}', style: TextStyle(fontSize: 11, color: context.muted)),
          ],
        ],
      ],
    );
  }

  /// Les autres noms, sans répéter le nom latin déjà affiché.
  static List<String> _otherNames(PlantSpeciesData data) =>
      data.synonyms.where((n) => n.toLowerCase() != data.latin.toLowerCase()).toList();

  Widget _buildRow(IconData icon, String label, String value) {
    if (value.isEmpty) return const SizedBox.shrink();
    return Builder(
      builder: (context) => ListTile(
        //leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
        title: Text(
          label,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: context.muted),
        ),
        subtitle: Text(value, style: TextStyle(fontSize: 15, color: context.colors.onSurface)),
        dense: true,
      ),
    );
  }

  Widget _buildCalendarRow(IconData icon, String label, List<int> months) {
    // Convertir [3, 4, 5] en "Mars, Avril, Mai"
    final monthNames = months.map((m) => _monthName(m)).join(', ');
    return _buildRow(icon, label, monthNames);
  }

  String _monthName(int m) {
    const names = ["Jan", "Fév", "Mar", "Avr", "Mai", "Juin", "Juil", "Aoû", "Sep", "Oct", "Nov", "Déc"];
    return names[m - 1];
  }

  String _catToString(PlantCategory cat) {
    switch (cat) {
      case PlantCategory.indoor:
        return "Intérieur";
      case PlantCategory.outdoor:
        return "Extérieur";
      case PlantCategory.vegetable:
        return "Potager";
    }
  }

  String _cycleToString(PlantCycle cycle) {
    switch (cycle) {
      case PlantCycle.annual:
        return "Annuelle (1 an)";
      case PlantCycle.biennial:
        return "Bisannuelle (2 ans)";
      case PlantCycle.perennial:
        return "Vivace (Revient chaque année)";
    }
  }

  String _waterNeedToString(int freq) {
    if (freq < 3) return "Très élevé (Tous les 2 jours)";
    if (freq < 7) return "Élevé (2 à 3 fois/semaine)";
    if (freq < 14) return "Moyen (1 fois/semaine)";
    return "Faible (Laisser sécher)";
  }

  String _fertilizerToString(int freq) {
    if (freq <= 0) return "Aucun besoin particulier";
    if (freq <= 15) return "Tous les 15 jours";
    if (freq <= 30) return "Mensuel";
    return "Tous les $freq jours";
  }
}
