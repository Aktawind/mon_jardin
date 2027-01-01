import 'dart:async';
import 'services/photo_storage.dart';
import 'package:flutter/material.dart';
import 'data/database_service.dart';
import 'services/notification_service.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'services/encyclopedia_service.dart';
import 'services/encyclopedia_photos.dart';
import 'services/share_receiver.dart';
import 'ui/screens/today_screen.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'ui/screens/my_plants_screen.dart';
import 'ui/theme/app_theme.dart';
import 'services/sync/sync_controller.dart';
import 'ui/common/sync_widgets.dart';

// Permet d'ouvrir un écran hors d'un widget (ex : photo partagée depuis la galerie)
final navigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await initializeDateFormatting('fr_FR', null);

  await PhotoStorage.init();
  await ThemeController.instance.load();

  final db = DatabaseService();
  await db.database;

  final notifService = NotificationService();
  // Toucher le résumé quotidien ouvre l'écran « Aujourd'hui »
  notifService.onDigestTapped = _openToday;
  await notifService.init();
  await notifService.requestPermissions();
  try {
    await EncyclopediaService().load();
    unawaited(EncyclopediaPhotos.instance.warmUp(EncyclopediaService().getAll()));
  } catch (e) {
    debugPrint("CRITICAL: Impossible de charger l'encyclopédie: $e");
    // On continue quand même pour lancer l'UI, sinon écran blanc
  }

  runApp(const MyApp());

  // Synchronisation Google Drive (si elle est activée)
  unawaited(SyncController.instance.start());

  // Application ouverte en touchant le résumé quotidien
  if (await notifService.launchedFromDigest()) unawaited(_openToday());

  // Photos partagées depuis la galerie (« Partager → Sève »)
  unawaited(ShareReceiver.start(navigatorKey));

  // Entretien en arrière-plan (ne retarde pas l'affichage) :
  // lignes orphelines des anciennes versions, et rappels recalculés
  // (un suivi désactivé ne doit plus sonner).
  unawaited(_maintenance(db, notifService));
}

Future<void> _openToday() async {
  // Le navigateur peut ne pas être encore construit au lancement
  for (var i = 0; i < 20 && navigatorKey.currentState == null; i++) {
    await WidgetsBinding.instance.endOfFrame;
  }
  navigatorKey.currentState?.push(MaterialPageRoute(builder: (_) => const TodayScreen()));
}

Future<void> _maintenance(DatabaseService db, NotificationService notifications) async {
  try {
    await db.cleanOrphans();
    await notifications.rescheduleAll();
  } catch (e) {
    debugPrint("Entretien au démarrage : $e");
  }
}

/// Android 15+ dessine l'appli sous la barre de navigation (boutons ou geste) :
/// on garde tout le contenu au-dessus, sur tous les écrans.
/// Le bandeau de synchro s'affiche en bas, au-dessus de la barre Android.
Widget appFrame(BuildContext context, Widget? child) => ColoredBox(
  color: Theme.of(context).colorScheme.surface,
  child: SafeArea(
    top: false,
    left: false,
    right: false,
    child: Column(
      children: [
        Expanded(child: child ?? const SizedBox.shrink()),
        const SyncBanner(),
      ],
    ),
  ),
);

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeController.instance,
      builder: (context, mode, _) => MaterialApp(
        navigatorKey: navigatorKey,
        builder: appFrame,
        debugShowCheckedModeBanner: false, // Enlève le bandeau "Debug"
        title: 'Sève',

        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],

        supportedLocales: const [
          Locale('en', ''), // Anglais, souvent laissé par défaut
          Locale('fr', 'FR'), // 🇫🇷 Le Français
        ],

        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: mode,
        home: const MyPlantsScreen(), // On lance l'écran d'accueil
      ),
    );
  }
}
