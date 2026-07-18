import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists the waiter's in-progress "Create Bill" cart drafts on-device.
///
/// Previously everything typed into Create Bill — items added to the cart,
/// the customer name/phone, payment method, even which draft tab was
/// active — lived only in [State] memory. Backgrounding the app, a low
/// memory kill, an accidental back-navigation, or a crash mid-order threw
/// all of it away, forcing the waiter to re-enter the whole order from
/// scratch.
///
/// This service mirrors the local half of the pattern already used by
/// [SettingsService] (a [SharedPreferences]-backed cache), except drafts
/// are purely local working state — not synced to Firestore — since they
/// are just scratch data until a bill is actually generated (at which
/// point [OrderService] persists the real [Order] to Firestore) or the
/// draft is explicitly closed/reset.
class DraftBillService {
  DraftBillService._();
  static final DraftBillService instance = DraftBillService._();

  static const _draftsKey = 'create_bill_drafts_v1';
  static const _activeIndexKey = 'create_bill_active_draft_index_v1';
  static const _counterKey = 'create_bill_draft_counter_v1';

  // In-memory warm cache, filled by [prefetch]. Lets Create Bill restore
  // its drafts on the very first frame instead of showing a flash of an
  // empty cart while SharedPreferences is read from disk.
  List<Map<String, dynamic>>? _cachedDrafts;
  int? _cachedActiveIndex;
  int? _cachedCounter;
  Future<void>? _prefetchFuture;

  /// Returns the last-saved drafts (as raw maps — see `DraftBill.toMap`/
  /// `fromMap` in create_bill_screen.dart), or null if nothing was ever
  /// saved or the saved data was corrupt.
  Future<List<Map<String, dynamic>>?> loadDrafts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_draftsKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as List;
      return decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {
      // Corrupt/unreadable cache — treat as "nothing saved".
      return null;
    }
  }

  Future<int> loadActiveIndex() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_activeIndexKey) ?? 0;
  }

  Future<int> loadCounter() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_counterKey) ?? 1;
  }

  /// Saves every current draft (including its cart, in whatever state it's
  /// in) plus which tab is active and the running draft-id counter, so a
  /// fresh app launch can restore the screen exactly as the waiter left
  /// it. Called after every cart/field edit — this is intentionally cheap
  /// (SharedPreferences + a small JSON blob) so it's safe to call often.
  Future<void> saveDrafts(
    List<Map<String, dynamic>> drafts, {
    required int activeIndex,
    required int counter,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_draftsKey, jsonEncode(drafts));
      await prefs.setInt(_activeIndexKey, activeIndex);
      await prefs.setInt(_counterKey, counter);
    } catch (_) {
      // Best-effort persistence — losing a single write isn't fatal, the
      // next edit will try again.
    }
  }

  /// Kicks off reading the persisted draft state in the background — call
  /// this once during app startup (see main.dart), well before Create Bill
  /// is ever opened. Safe to call more than once; only the first call
  /// actually touches disk, later callers just await the same result.
  Future<void> prefetch() {
    return _prefetchFuture ??= () async {
      try {
        _cachedDrafts = await loadDrafts();
        _cachedActiveIndex = await loadActiveIndex();
        _cachedCounter = await loadCounter();
      } catch (_) {
        // Leave the cache empty — callers fall back to their own
        // in-memory defaults, same as if nothing had ever been saved.
      }
    }();
  }

  List<Map<String, dynamic>>? get cachedDrafts => _cachedDrafts;
  int get cachedActiveIndex => _cachedActiveIndex ?? 0;
  int get cachedCounter => _cachedCounter ?? 1;

  /// Wipes all persisted draft state. Not currently called automatically
  /// (a settled/closed draft is simply re-saved as empty so it still
  /// restores correctly), but kept available for a future "clear all"
  /// action or logout flow.
  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_draftsKey);
    await prefs.remove(_activeIndexKey);
    await prefs.remove(_counterKey);
  }
}
