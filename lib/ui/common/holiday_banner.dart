/*
* Bandeau du mode vacances (accueil et « Aujourd'hui ») :
* - avant le départ : rappel des dates ;
* - pendant l'absence : rappels en pause, bouton « Je suis de retour » ;
* - au retour : « Tout remettre au vert » note comme faits les arrosages qui
*   se sont accumulés, pour repartir d'un calendrier propre.
*/

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../data/database_service.dart';
import '../../services/notification_service.dart';
import '../../services/preferences_service.dart';
import '../screens/holiday_screen.dart';
import '../theme/app_theme.dart';

class HolidayBanner extends StatefulWidget {
  /// Appelé après un changement (arrosages notés, vacances terminées).
  final VoidCallback? onChanged;

  const HolidayBanner({super.key, this.onChanged});

  @override
  State<HolidayBanner> createState() => HolidayBannerState();
}

class HolidayBannerState extends State<HolidayBanner> {
  DateTimeRange? _holiday;
  int _lateWater = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    reload();
  }

  /// À rappeler quand l'écran se recharge.
  Future<void> reload() async {
    final holiday = await PreferencesService().getHoliday();
    var late = 0;
    if (holiday != null && !_today.isBefore(holiday.end)) {
      late = (await NotificationService().digestFor(DateTime.now(), full: true)).water.length;
    }
    if (mounted) {
      setState(() {
        _holiday = holiday;
        _lateWater = late;
      });
    }
  }

  static DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  static String _date(DateTime d) => DateFormat('d MMMM', 'fr_FR').format(d);

  Future<void> _backHome() async {
    await PreferencesService().setHoliday(DateTimeRange(start: _holiday!.start, end: _today));
    await NotificationService().rescheduleAll();
    await reload();
  }

  Future<void> _finish({required bool allGreen}) async {
    setState(() => _busy = true);
    if (allGreen) {
      final late = (await NotificationService().digestFor(DateTime.now(), full: true)).water;
      for (final entry in late) {
        await DatabaseService().updatePlantWatering(entry.plant.id);
      }
    }
    await PreferencesService().setHoliday(null);
    await NotificationService().rescheduleAll();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _holiday = null;
    });
    widget.onChanged?.call();
    if (allGreen) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Tout est remis au vert : $_lateWater arrosage${_lateWater > 1 ? 's' : ''} noté${_lateWater > 1 ? 's' : ''} 🌿")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final holiday = _holiday;
    if (holiday == null) return const SizedBox.shrink();
    final today = _today;

    final Widget content;
    if (today.isBefore(holiday.start)) {
      content = _row(
        "Vacances du ${_date(holiday.start)} au ${_date(holiday.end)}",
        "Les rappels seront en pause pendant l'absence.",
        [
          TextButton(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HolidayScreen())),
            child: const Text("Préparer"),
          ),
        ],
      );
    } else if (today.isBefore(holiday.end)) {
      content = _row(
        "En vacances jusqu'au ${_date(holiday.end)}",
        "Les rappels sont en pause.",
        [TextButton(onPressed: _backHome, child: const Text("Je suis de retour"))],
      );
    } else {
      content = _row(
        "Bon retour ! 🌿",
        _lateWater == 0
            ? "Aucun arrosage en retard."
            : "$_lateWater plante${_lateWater > 1 ? 's attendent' : ' attend'} de l'eau. Une fois tout arrosé, "
                "« Tout remettre au vert » les note comme arrosées aujourd'hui.",
        [
          TextButton(onPressed: _busy ? null : () => _finish(allGreen: false), child: const Text("Fermer")),
          if (_lateWater > 0)
            FilledButton.icon(
              onPressed: _busy ? null : () => _finish(allGreen: true),
              icon: const Icon(Icons.check),
              label: const Text("Tout remettre au vert"),
            ),
        ],
      );
    }

    return Card(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      color: context.tintLight(Colors.teal),
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(padding: const EdgeInsets.fromLTRB(16, 12, 8, 4), child: content),
    );
  }

  Widget _row(String title, String text, List<Widget> actions) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.beach_access, color: context.accent(Colors.teal)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(title, style: TextStyle(fontWeight: FontWeight.bold, color: context.onTint(Colors.teal))),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.only(left: 32, right: 8),
          child: Text(text, style: TextStyle(color: context.onTint(Colors.teal))),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: actions),
        ),
      ],
    );
  }
}
