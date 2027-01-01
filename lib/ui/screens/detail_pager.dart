/*
* Fiches qu'on fait défiler sur le côté : plante suivante ou précédente de la
* liste d'où l'on vient (mes plantes, encyclopédie, guide d'achat).
*/

import 'package:flutter/material.dart';

import '../../models/plant.dart';
import '../../models/plant_species_data.dart';
import 'encyclopedia_detail_screen.dart';
import 'plant_detail_screen.dart';

class DetailPager<T> extends StatefulWidget {
  const DetailPager({super.key, required this.items, required this.initialIndex, required this.page, required this.id});

  final List<T> items;
  final int initialIndex;
  final Widget Function(T item) page;
  final String Function(T item) id;

  @override
  State<DetailPager<T>> createState() => _DetailPagerState<T>();
}

class _DetailPagerState<T> extends State<DetailPager<T>> {
  late final _controller = PageController(initialPage: widget.initialIndex);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PageView.builder(
      controller: _controller,
      itemCount: widget.items.length,
      itemBuilder: (_, i) => KeyedSubtree(key: ValueKey(widget.id(widget.items[i])), child: widget.page(widget.items[i])),
    );
  }
}

/// Ouvre la fiche d'une de mes plantes, en pouvant passer aux voisines.
Route<void> plantPagerRoute(List<Plant> plants, Plant plant) {
  final list = List<Plant>.of(plants);
  final index = list.indexWhere((p) => p.id == plant.id);
  return MaterialPageRoute(
    builder: (_) => DetailPager<Plant>(
      items: index < 0 ? [plant] : list,
      initialIndex: index < 0 ? 0 : index,
      id: (p) => p.id,
      page: (p) => PlantDetailScreen(plant: p),
    ),
  );
}

/// Ouvre une fiche de l'encyclopédie, en pouvant passer aux voisines.
Route<void> encyclopediaPagerRoute(List<PlantSpeciesData> entries, PlantSpeciesData entry) {
  final list = List<PlantSpeciesData>.of(entries);
  final index = list.indexWhere((e) => e.species == entry.species);
  return MaterialPageRoute(
    builder: (_) => DetailPager<PlantSpeciesData>(
      items: index < 0 ? [entry] : list,
      initialIndex: index < 0 ? 0 : index,
      id: (e) => e.species,
      page: (e) => EncyclopediaDetailScreen(data: e),
    ),
  );
}
