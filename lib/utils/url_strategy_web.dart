import 'package:flutter_web_plugins/flutter_web_plugins.dart';

/// Without this, Flutter web defaults to hash-based routing (e.g.
/// "yoursite.com/#/menu/T1"). A guest typing or scanning a QR link to
/// plain "yoursite.com/menu/T1" (no #) would then be read as route "/"
/// and land on the staff Splash/Login screen instead of the menu. This
/// makes real paths like "/menu/T1" work directly, matching what the QR
/// codes screen actually encodes.
void configureUrlStrategy() {
  usePathUrlStrategy();
}
