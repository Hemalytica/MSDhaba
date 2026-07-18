import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../theme/app_theme.dart';
import '../models/models.dart';
import '../services/table_service.dart';
import 'qr_menu_screen.dart';

/// Base URL the QR codes point to.
///
/// This used to be a hardcoded placeholder ('https://hotelpos.app') that
/// isn't a real, deployed address — so scanning the QR code with a phone
/// tried to load a site that doesn't exist, and nothing happened.
///
/// Instead, on web we read the ORIGIN the app is actually currently being
/// served from (Uri.base), so the QR always points somewhere real:
///  - Running locally via `flutter run -d chrome` → encodes
///    http://localhost:<port>, which only works for scans on the SAME
///    machine (a phone can't reach a laptop's "localhost").
///  - Running with `flutter run -d chrome --web-hostname 0.0.0.0` (or
///    `flutter build web` + serving with your machine's LAN IP) → encodes
///    that LAN IP, so a phone on the same Wi-Fi CAN scan and load it.
///  - Once deployed to a real host (Firebase Hosting, Netlify, Vercel,
///    your own domain, etc.) → automatically encodes that real domain,
///    no code change needed.
/// On non-web builds there's no meaningful "current URL", so this falls
/// back to a placeholder that should be replaced with your deployed
/// domain before generating QR codes from a non-web build.
String get kQrMenuBaseUrl =>
    kIsWeb ? Uri.base.origin : 'https://your-deployed-domain.example';

class QrCodesScreen extends StatelessWidget {
  const QrCodesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Table QR Codes',
            style: TextStyle(
                fontWeight: FontWeight.bold,
                color: AppDynamic.textPrimary(context))),
        backgroundColor: AppDynamic.card(context),
        elevation: 1,
      ),
      body: ValueListenableBuilder<List<RestaurantTable>>(
        valueListenable: TableService.instance.tables,
        builder: (context, tables, _) {
          return GridView.builder(
            padding: const EdgeInsets.all(16),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              childAspectRatio: 0.72,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
            ),
            itemCount: tables.length,
            itemBuilder: (_, i) {
              final t = tables[i];
              return Card(
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => showTableQrDialog(context, t),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        // Size the QR to whatever space this cell actually
                        // has, instead of a fixed pixel size. A fixed size
                        // QrImageView inside a tight grid cell can overflow
                        // its constraints, which corrupts layout for the
                        // whole cell and makes it unhittable/uninteractable
                        // (the "Cannot hit test a render box with no size"
                        // crash) the next time it's tapped.
                        final qrSize =
                            constraints.maxWidth.clamp(60.0, 140.0);
                        return Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            QrImageView(
                              data: '$kQrMenuBaseUrl/menu/${t.id}',
                              version: QrVersions.auto,
                              size: qrSize,
                              gapless: true,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              t.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                            const SizedBox(height: 2),
                            const Text(
                              'Tap to share / preview',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 10, color: AppColors.mediumGray),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// Shared dialog so a single table's QR can be opened from the QR Codes
/// gallery or directly from a table's detail screen.
void showTableQrDialog(BuildContext context, RestaurantTable table) {
  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text('${table.name} · QR Menu'),
      content: SizedBox(
        width: 260,
        child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          QrImageView(
            data: '$kQrMenuBaseUrl/menu/${table.id}',
            version: QrVersions.auto,
            size: 200,
            gapless: true,
          ),
          const SizedBox(height: 12),
          Text(
            '$kQrMenuBaseUrl/menu/${table.id}',
            style: const TextStyle(fontSize: 11, color: AppColors.mediumGray),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          const Text(
            'Guests scan this to open the menu and order directly from their phone.',
            style: TextStyle(fontSize: 11, color: AppColors.mediumGray),
            textAlign: TextAlign.center,
          ),
        ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Close'),
        ),
        FilledButton.icon(
          onPressed: () {
            Navigator.pop(ctx);
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => QrMenuScreen(tableId: table.id),
              ),
            );
          },
          icon: const Icon(Icons.visibility_outlined),
          label: const Text('Preview Menu'),
          style:
              FilledButton.styleFrom(backgroundColor: AppColors.primaryOrange),
        ),
      ],
    ),
  );
}
