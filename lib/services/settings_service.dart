import 'package:cloud_firestore/cloud_firestore.dart' hide Order;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Global store for business-wide settings (Hotel Name, GSTIN, Phone,
/// UPI ID, ...).
///
/// Previously these lived only in [SharedPreferences] on whatever single
/// device the owner happened to set them on. Since Table Management, the
/// Cashier's Create Bill screen, and every printed receipt all read the
/// same keys, that meant: set the UPI ID on the manager's phone and the
/// waiter's tablet still shows "No UPI configured"; reinstall the app, or
/// wipe app storage, and the hotel name/GSTIN/UPI ID the owner "saved"
/// vanish for good, because nothing was ever actually written anywhere
/// durable.
///
/// This service mirrors the pattern already used by [CustomerService] /
/// [OrderService]: a single Firestore document (`settings/business`) is
/// the source of truth, kept live via a snapshot listener so every device
/// updates instantly, while a [SharedPreferences] copy is kept as an
/// instant-paint / fully-offline fallback (Firestore's own offline
/// persistence, enabled in main.dart, backs the writes/reads too).
class SettingsService {
  SettingsService._() {
    _ready = _loadCache();
    _listen();
  }
  static final SettingsService instance = SettingsService._();

  static const _docPath = 'settings';
  static const _docId = 'business';

  final DocumentReference<Map<String, dynamic>> _doc =
      FirebaseFirestore.instance.collection(_docPath).doc(_docId);

  /// Current known settings. Starts empty until [_loadCache] (near-instant)
  /// and/or the first Firestore snapshot populate it.
  final ValueNotifier<Map<String, dynamic>> values =
      ValueNotifier<Map<String, dynamic>>({});

  /// Resolves once the local SharedPreferences cache has been read into
  /// [values], so callers that need a value right away (e.g. a screen's
  /// initial load) can `await SettingsService.instance.ready` first
  /// instead of racing the async cache read and reading an empty map.
  late final Future<void> _ready;
  Future<void> get ready => _ready;

  Future<void> _loadCache() async {
    final prefs = await SharedPreferences.getInstance();
    final merged = Map<String, dynamic>.from(values.value);
    for (final key in _stringKeys) {
      final v = prefs.getString(key);
      if (v != null) merged[key] = v;
    }
    values.value = merged;
  }

  void _listen() {
    _doc.snapshots().listen((snap) async {
      final data = snap.data();
      if (data == null) return;
      values.value = {...values.value, ...data};
      // Keep the local cache in sync too, so the next cold start (even
      // fully offline, before Firestore's own cache resolves) still shows
      // the last-known-good values instantly.
      final prefs = await SharedPreferences.getInstance();
      for (final entry in data.entries) {
        if (entry.value is String) {
          await prefs.setString(entry.key, entry.value as String);
        }
      }
    }, onError: (_) {
      // Offline — keep whatever's already cached locally.
    });
  }

  static const _stringKeys = [
    'business_name',
    'business_gstin',
    'business_phone',
    'business_address',
    'upi_id',
  ];

  String getString(String key, [String fallback = '']) =>
      values.value[key] as String? ?? fallback;

  /// Writes a single setting so it's visible on every device and survives
  /// reinstalls. Updates the local cache immediately (optimistic) so the
  /// UI reflects the change right away even before the Firestore round
  /// trip completes.
  ///
  /// Returns `true` once the write has actually reached Firestore, `false`
  /// if it failed for a real reason (e.g. permission-denied) rather than
  /// just being offline. Callers should check this and tell the user when
  /// it's `false` — previously this was swallowed entirely, so a failed
  /// cloud write looked identical to a successful one and the owner had no
  /// way to know their change never left this device.
  Future<bool> setString(String key, String value) async {
    values.value = {...values.value, key: value};
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, value);
    try {
      await _doc.set({key: value}, SetOptions(merge: true));
      return true;
    } catch (e) {
      // Genuine failures (permission-denied, etc.) are reported back.
      // Firestore's own offline persistence still queues the write locally
      // and retries it once connectivity returns, so this isn't lost data
      // — but the caller/owner should still be told it hasn't synced yet.
      debugPrint('SettingsService.setString($key) failed: $e');
      return false;
    }
  }
}
