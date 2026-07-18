import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Plays the app's short sound effects: the "beep" on adding an item to a
/// bill/order, and the notification chime for important real-time alerts
/// (waiter call, bill requested, low stock).
///
/// Previously the item-add beep only worked on web (it shelled out to the
/// browser's Web Audio API via `dart:js`), so it was silent — or simply
/// wouldn't build — on Android/iOS/macOS. Both sounds now go through
/// [audioplayers], which works the same way on every platform this app
/// ships to.
///
/// Both respect the "Sound Effects" toggle on the Settings screen
/// (`sound_effects` in SharedPreferences, defaulting to on).
class SoundService {
  SoundService._();

  static final AudioPlayer _player = AudioPlayer()
    ..setReleaseMode(ReleaseMode.stop)
    ..setPlayerMode(PlayerMode.lowLatency);

  static Future<bool> _isSoundEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool('sound_effects') ?? true;
    } catch (_) {
      // If prefs can't be read for some reason, don't let that silence
      // sound effects entirely — fall back to the same default the
      // Settings screen uses.
      return true;
    }
  }

  static Future<void> _play(String asset, double volume) async {
    if (!await _isSoundEnabled()) return;
    try {
      // Restart from the beginning even if a previous sound is still
      // finishing, so rapid actions (several items added quickly, or
      // back-to-back notifications) each get a clean, audible cue rather
      // than queuing up.
      await _player.stop();
      await _player.play(AssetSource(asset), volume: volume);
    } catch (e) {
      // Best-effort only — a missing audio device/codec on some platform
      // must never crash or block the action the sound was accompanying.
      debugPrint('SoundService: failed to play "$asset" — $e');
    }
  }

  /// Short beep played when an item is added to a bill/order.
  static Future<void> playBeep() => _play('sounds/beep.wav', 0.6);

  /// Chime played for an important, real-time notification — the same set
  /// of events that surface in the notification bell (waiter call, bill
  /// requested, low stock). See `NotificationService.isImportant`.
  static Future<void> playNotification() =>
      _play('sounds/notification.wav', 0.7);
}
