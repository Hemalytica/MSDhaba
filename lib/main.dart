import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'utils/url_strategy.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'screens/splash_screen.dart';
import 'screens/qr_menu_screen.dart';
import 'services/push_notification_service.dart';
import 'services/menu_service.dart';
import 'services/category_service.dart';
import 'services/draft_bill_service.dart';
import 'theme/app_theme.dart';
import 'firebase_options.dart';

/// Global notifier so any widget can toggle the theme.
final themeModeNotifier = ValueNotifier<ThemeMode>(ThemeMode.light);

Future<void> loadSavedTheme() async {
  final prefs = await SharedPreferences.getInstance();
  final isDark = prefs.getBool('dark_mode') ?? false;
  themeModeNotifier.value = isDark ? ThemeMode.dark : ThemeMode.light;
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Without this, Flutter web defaults to hash-based routing (e.g.
  // "yoursite.com/#/menu/T1"). A guest typing or scanning a QR link to
  // plain "yoursite.com/menu/T1" (no #) would then be read as route "/"
  // and land on the staff Splash/Login screen instead of the menu. This
  // makes real paths like "/menu/T1" work directly, matching what the QR
  // codes screen actually encodes. No-op on non-web platforms.
  configureUrlStrategy();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // Must be registered before runApp so a push can wake the app from a
  // terminated state. Actual permission request + token registration
  // happens later, once a user is signed in (see PushNotificationService).
  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  // Persist Firestore data to local disk/IndexedDB and queue writes made
  // while offline so the POS keeps working without internet and syncs
  // automatically the moment connectivity returns.
  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: true,
    cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
  );
  await loadSavedTheme();
  await MenuService.instance.init();
  await CategoryService.instance.init();
  // Fire-and-forget: warms the Create Bill draft cache in the background so
  // it's already available (no disk read, no flash of an empty cart) the
  // moment the waiter actually opens Create Bill.
  DraftBillService.instance.prefetch();
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  runApp(const MSDhabaApp());
}

/// Resolves a [RouteSettings] to a page.
///
/// Handles QR-code deep links of the form /menu/<tableId>, so a guest
/// scanning a table's QR code lands straight on that table's ordering
/// menu — no login required. Everything else falls back to the normal
/// staff Splash screen.
Route<dynamic> _routeFor(RouteSettings settings) {
  final uri = Uri.parse(settings.name ?? '/');
  if (uri.pathSegments.length == 2 && uri.pathSegments.first == 'menu') {
    final tableId = uri.pathSegments[1];
    return MaterialPageRoute(
      builder: (_) => QrMenuScreen(tableId: tableId),
      settings: settings,
    );
  }
  return MaterialPageRoute(
    builder: (_) => const SplashScreen(),
    settings: settings,
  );
}

class MSDhabaApp extends StatelessWidget {
  const MSDhabaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeModeNotifier,
      builder: (_, mode, __) => MaterialApp(
        title: 'MSDhaba',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: mode,
        onGenerateRoute: _routeFor,
        // Without this, Flutter's default deep-link handling resolves a
        // path like "/menu/T1" one segment at a time ("/menu", then
        // "/menu/T1"). The intermediate "/menu" segment doesn't match the
        // QR-menu check in _routeFor, so it falls through to SplashScreen,
        // which then gets pushed onto the stack *underneath* the menu
        // route. The guest sees the menu on top, but the staff
        // Splash/Login screen is sitting right behind it (reachable via
        // the back button). Overriding onGenerateInitialRoutes makes the
        // very first route built from a direct link be the menu itself —
        // nothing else on the stack.
        //
        // Note: Flutter forbids combining `home` with
        // `onGenerateInitialRoutes` (it asserts on startup), so the "/"
        // case is no longer handled via `home` — it's handled by
        // _routeFor's fallback branch instead, which returns SplashScreen
        // for any path that isn't /menu/<tableId>, including "/".
        onGenerateInitialRoutes: (initialRouteName) {
          return [_routeFor(RouteSettings(name: initialRouteName))];
        },
      ),
    );
  }
}
