/*
* Écran « Mode vacances » : on choisit ses dates de départ et de retour.
* - Les rappels sont mis en pause pendant l'absence (ils reprennent au retour).
* - Pour chaque plante : quoi faire avant de partir, et les jours exacts où la
*   personne qui passe doit arroser (d'après la fréquence de la fiche).
* - Export PDF pour soi et pour la personne qui passe.
*/

import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'package:intl/intl.dart';
import '../../data/database_service.dart';
import '../../services/holiday_service.dart';
import '../../services/notification_service.dart';
import '../../services/pdf_service.dart';
import '../../services/preferences_service.dart';
import '../common/main_drawer.dart';

class HolidayScreen extends StatefulWidget {
  const HolidayScreen({super.key});

  @override
  State<HolidayScreen> createState() => _HolidayScreenState();
}

class _HolidayScreenState extends State<HolidayScreen> {
  DateTimeRange? _range;
  List<HolidayAdvice> _adviceList = [];
  bool _showNannyMode = false; // false = préparation, true = consignes
  bool _loading = true;

  static String _date(DateTime d, [String pattern = 'd MMMM']) => DateFormat(pattern, 'fr_FR').format(d);

  @override
  void initState() {
    super.initState();
    _restore();
  }

  /// Vacances déjà programmées : on les réaffiche.
  Future<void> _restore() async {
    final saved = await PreferencesService().getHoliday();
    final today = DateUtils.dateOnly(DateTime.now());
    if (saved != null && saved.end.isAfter(today)) {
      _range = saved;
      await _generate();
    } else if (mounted) {
      setState(() => _loading = false);
    }
  }

  Future<void> _pickDates() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final first = _range != null && _range!.start.isBefore(today) ? _range!.start : today;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: first,
      lastDate: today.add(const Duration(days: 365)),
      initialDateRange: _range,
      locale: const Locale("fr", "FR"),
      helpText: "Départ et retour",
      saveText: "Valider",
      fieldStartLabelText: "Départ",
      fieldEndLabelText: "Retour",
    );
    if (picked == null) return;
    setState(() {
      _range = picked;
      _loading = true;
    });
    await PreferencesService().setHoliday(picked);
    await NotificationService().rescheduleAll();
    await _generate();
  }

  Future<void> _cancel() async {
    await PreferencesService().setHoliday(null);
    await NotificationService().rescheduleAll();
    if (!mounted) return;
    setState(() {
      _range = null;
      _adviceList = [];
    });
  }

  Future<void> _generate() async {
    final plants = await DatabaseService().getPlants();
    final advice = HolidayService().generateAdvice(plants, _range!.start, _range!.end);
    // Plantes à arroser d'abord, puis par pièce et par nom
    advice.sort((a, b) {
      if (a.needsVisit != b.needsVisit) return a.needsVisit ? -1 : 1;
      final room = (a.plant.room ?? a.plant.location).compareTo(b.plant.room ?? b.plant.location);
      return room != 0 ? room : a.plant.displayName.compareTo(b.plant.displayName);
    });
    if (!mounted) return;
    setState(() {
      _adviceList = advice;
      _loading = false;
    });
  }

  List<DateTime> get _visitDays => ({for (final a in _adviceList) ...a.waterDates}.toList()..sort());

  @override
  Widget build(BuildContext context) {
    final range = _range;
    return Scaffold(
      appBar: AppBar(
        title: const Text("Mode vacances"),
        backgroundColor: context.barBg,
        foregroundColor: context.onBar,
      ),
      drawer: Navigator.of(context).canPop() ? null : const MainDrawer(currentIndex: 5),
      body: Column(
        children: [
          // 1. DATES
          Container(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            width: double.infinity,
            decoration: BoxDecoration(
              color: context.tintLight(Colors.teal),
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
            ),
            child: Column(
              children: [
                Text(
                  "Préparez votre absence sereinement",
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: context.accent(Colors.teal)),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: _pickDates,
                  icon: const Icon(Icons.edit_calendar),
                  label: Text(range == null
                      ? "Choisir mes dates"
                      : "${_date(range.start, 'd MMM')} au ${_date(range.end, 'd MMM')} "
                          "(${range.end.difference(range.start).inDays} nuits)"),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: context.colors.surface,
                    foregroundColor: Theme.of(context).colorScheme.primary,
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  ),
                ),
                if (range != null) ...[
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.notifications_paused, size: 18, color: context.onTint(Colors.teal)),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          "Rappels en pause du ${_date(range.start)} au ${_date(range.end)}",
                          style: TextStyle(color: context.onTint(Colors.teal)),
                        ),
                      ),
                    ],
                  ),
                  TextButton(onPressed: _cancel, child: const Text("Annuler ces vacances")),
                ],
              ],
            ),
          ),

          // 2. CONSEILS
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: Colors.teal))
                : range == null
                    ? _buildEmptyState()
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 80),
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 16.0),
                            child: SegmentedButton<bool>(
                              segments: const [
                                ButtonSegment(value: false, label: Text("Avant de partir"), icon: Icon(Icons.checklist)),
                                ButtonSegment(value: true, label: Text("Pendant l'absence"), icon: Icon(Icons.people)),
                              ],
                              selected: {_showNannyMode},
                              onSelectionChanged: (s) => setState(() => _showNannyMode = s.first),
                            ),
                          ),
                          _summary(),
                          const SizedBox(height: 12),
                          ..._adviceList.map(_card),
                        ],
                      ),
          ),
        ],
      ),

      // EXPORT PDF
      floatingActionButton: (_adviceList.isNotEmpty)
          ? FloatingActionButton.extended(
              onPressed: () {
                showModalBottomSheet(
                  context: context,
                  builder: (ctx) => SafeArea(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ListTile(
                          leading: const Icon(Icons.picture_as_pdf),
                          title: const Text("Dossier complet"),
                          subtitle: const Text("Avant de partir + pendant l'absence"),
                          onTap: () {
                            Navigator.pop(ctx);
                            _exportPdf(PdfMode.all);
                          },
                        ),
                        ListTile(
                          leading: const Icon(Icons.checklist),
                          title: const Text("Fiche préparation"),
                          subtitle: const Text("Pour moi avant de partir"),
                          onTap: () {
                            Navigator.pop(ctx);
                            _exportPdf(PdfMode.preparation);
                          },
                        ),
                        ListTile(
                          leading: const Icon(Icons.person),
                          title: const Text("Fiche consignes"),
                          subtitle: const Text("Pour la personne qui passe"),
                          onTap: () {
                            Navigator.pop(ctx);
                            _exportPdf(PdfMode.nanny);
                          },
                        ),
                      ],
                    ),
                  ),
                );
              },
              label: const Text("Exporter"),
              icon: const Icon(Icons.share),
              backgroundColor: Theme.of(context).colorScheme.secondary,
            )
          : null,
    );
  }

  /// Encadré en tête : conseils généraux, ou jours de passage.
  Widget _summary() {
    final String text;
    final IconData icon;
    if (_showNannyMode) {
      final days = _visitDays;
      final count = _adviceList.where((a) => a.needsVisit).length;
      icon = Icons.event;
      text = days.isEmpty
          ? "Personne n'a besoin de passer : toutes les plantes tiennent jusqu'à votre retour."
          : "Jours de passage : ${HolidayService.datesText(days)}.\n"
              "$count plante${count > 1 ? 's' : ''} à arroser.";
    } else {
      icon = Icons.info_outline;
      text = "Pour toutes les plantes : retirer les feuilles mortes et les fleurs fanées, "
          "vérifier qu'il n'y a pas de parasites.";
    }
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: context.tintLight(Colors.amber), borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          Icon(icon, color: context.accent(Colors.amber)),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }

  Widget _card(HolidayAdvice item) {
    final text = _showNannyMode ? item.instruction : item.preparation;
    if (text.isEmpty) return const SizedBox.shrink();
    final water = _showNannyMode && item.needsVisit;
    return Card(
      elevation: 1,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        side: water ? BorderSide(color: context.accent(Colors.blue), width: 1.5) : BorderSide.none,
        borderRadius: BorderRadius.circular(12),
      ),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: context.tint(water ? Colors.blue : Colors.teal),
          child: Icon(water ? Icons.water_drop : Icons.spa, color: context.onTint(water ? Colors.blue : Colors.teal)),
        ),
        title: Text(item.plant.displayName, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(text),
        trailing: Text(item.plant.room ?? item.plant.location, style: TextStyle(fontSize: 11, color: context.muted)),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.beach_access, size: 64, color: context.subtle),
            const SizedBox(height: 16),
            Text(
              "Choisissez vos dates de départ et de retour.\n"
              "Sève vous dira quoi faire avant de partir, quels jours quelqu'un doit passer arroser, "
              "et mettra les rappels en pause.",
              textAlign: TextAlign.center,
              style: TextStyle(color: context.muted),
            ),
          ],
        ),
      ),
    );
  }

  void _exportPdf(PdfMode mode) {
    final rangeText = "Du ${_date(_range!.start)} au ${_date(_range!.end)}";
    PdfService().generateHolidayPdf(_adviceList, rangeText, mode);
  }
}
