import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../main.dart' show themeModeNotifier;
import '../services/auth_service.dart';
import '../services/push_notification_service.dart';
import '../services/settings_service.dart';
import '../theme/app_theme.dart';
import 'login_screen.dart';

Future<void> performLogout(BuildContext context) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (_) => AlertDialog(
      title: const Text('Logout'),
      content: const Text('Are you sure you want to logout?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child:
              const Text('Logout', style: TextStyle(color: AppColors.errorRed)),
        ),
      ],
    ),
  );
  if (confirmed != true) return;

  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool('remember_me', false);
  try {
    // Best-effort — must never block the actual sign-out below.
    await PushNotificationService.instance.clearTokenOnLogout();
  } catch (_) {}

  try {
    await FirebaseAuth.instance.signOut();
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not log out: $e'),
          backgroundColor: AppColors.errorRed,
        ),
      );
    }
    return;
  }

  if (context.mounted) {
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  // Toggles
  bool _bluetoothPrinter = true;
  bool _darkMode = false;
  bool _soundEffects = true;
  String _selectedPrinter = 'Epson TM-T20III';

  // Business detail controllers
  final _hotelNameCtrl = TextEditingController();
  final _gstinCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _upiIdCtrl = TextEditingController();

  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final settings = SettingsService.instance;
    await settings.ready;
    setState(() {
      _hotelNameCtrl.text = settings.getString('business_name');
      _gstinCtrl.text = settings.getString('business_gstin');
      _phoneCtrl.text = settings.getString('business_phone');
      _upiIdCtrl.text = settings.getString('upi_id');
      _darkMode = prefs.getBool('dark_mode') ?? false;
      _bluetoothPrinter = prefs.getBool('bluetooth_printer') ?? true;
      _soundEffects = prefs.getBool('sound_effects') ?? true;
      _selectedPrinter =
          prefs.getString('selected_printer') ?? 'Epson TM-T20III';
      _loading = false;
    });
  }

  Future<void> _savePrefs() async {
    // Persists everything, including the toggles (which are also
    // auto-saved individually the instant they're flipped — see
    // _persistBool/_persistString below). Re-saving here just guarantees
    // the business-detail text fields (which only save on this explicit
    // button tap) and the toggles are all in sync as of "now".
    //
    // Business-identity fields go through SettingsService so they're
    // written to Firestore (`settings/business`), not just this device's
    // local SharedPreferences — otherwise the Hotel Name/GSTIN/Phone/UPI
    // ID set here would never show up on any other device (Waiter App,
    // Cashier, Table Management) and would be lost entirely if this
    // device's app data was ever cleared or the app reinstalled.
    final results = await Future.wait([
      SettingsService.instance
          .setString('business_name', _hotelNameCtrl.text.trim()),
      SettingsService.instance
          .setString('business_gstin', _gstinCtrl.text.trim()),
      SettingsService.instance
          .setString('business_phone', _phoneCtrl.text.trim()),
      SettingsService.instance
          .setString('upi_id', _upiIdCtrl.text.trim()),
    ]);
    final cloudSyncFailed = results.any((ok) => !ok);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('dark_mode', _darkMode);
    await prefs.setBool('bluetooth_printer', _bluetoothPrinter);
    await prefs.setBool('sound_effects', _soundEffects);
    await prefs.setString('selected_printer', _selectedPrinter);

    // Apply theme immediately
    themeModeNotifier.value = _darkMode ? ThemeMode.dark : ThemeMode.light;

    if (!mounted) return;

    if (cloudSyncFailed) {
      // Saved locally (this device is fine), but the business details
      // didn't reach Firestore — so other devices / a reinstall won't see
      // this change yet. Tell the owner instead of pretending it worked.
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Saved on this device, but couldn\'t sync to the cloud. '
              'Other devices won\'t see this change until it syncs — '
              'check your connection and try again.'),
          backgroundColor: AppColors.errorRed,
          duration: Duration(seconds: 5),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Settings saved successfully!'),
          backgroundColor: AppColors.accentGreen,
        ),
      );
    }
  }

  /// Writes a single bool setting to disk the instant a switch is
  /// flipped, instead of waiting for "SAVE SETTINGS" to be tapped.
  /// Without this, toggles only changed in-memory `setState` — closing
  /// the app (or even just navigating away, since this screen stays
  /// alive inside the bottom-nav IndexedStack) before hitting the save
  /// button silently discarded whatever the user had just switched.
  Future<void> _persistBool(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
  }

  Future<void> _persistString(String key, String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, value);
  }

  @override
  void dispose() {
    _hotelNameCtrl.dispose();
    _gstinCtrl.dispose();
    _phoneCtrl.dispose();
    _upiIdCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings',
            style: TextStyle(fontWeight: FontWeight.bold)),
        elevation: 1,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ── Account & Role ────────────────────────────────────────────
          _SectionHeader(icon: Icons.badge_outlined, title: 'Account'),
          ValueListenableBuilder<AppUser?>(
            valueListenable: AuthService.instance.currentUser,
            builder: (context, user, __) => Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.person_outline,
                        color: AppColors.primaryOrange),
                    title: Text(user?.name ?? '—'),
                    subtitle: Text(user?.email ?? ''),
                    trailing: Chip(
                      label: Text(user?.role.label ?? '',
                          style: const TextStyle(fontSize: 11)),
                      backgroundColor:
                          AppColors.primaryOrange.withOpacity(0.12),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // ── Business Details ──────────────────────────────────────────
          _SectionHeader(
              icon: Icons.business_outlined, title: 'Business Details'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _SettingTextField(
                    controller: _hotelNameCtrl,
                    label: 'Hotel / Restaurant Name',
                    icon: Icons.storefront_outlined,
                  ),
                  const SizedBox(height: 14),
                  _SettingTextField(
                    controller: _gstinCtrl,
                    label: 'GSTIN Number',
                    icon: Icons.receipt_long_outlined,
                  ),
                  const SizedBox(height: 14),
                  _SettingTextField(
                    controller: _phoneCtrl,
                    label: 'Contact Phone',
                    icon: Icons.phone_outlined,
                    keyboardType: TextInputType.phone,
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // ── UPI Payment Settings (Owner only) ─────────────────────────
          ValueListenableBuilder<AppUser?>(
            valueListenable: AuthService.instance.currentUser,
            builder: (context, user, __) {
              if (user?.role != AppRole.owner) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SectionHeader(
                      icon: Icons.qr_code_2_outlined, title: 'UPI Payment'),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Set your UPI ID so customers can pay digitally. A QR code will be auto-generated and shown at checkout.',
                            style: TextStyle(
                                fontSize: 12, color: AppColors.mediumGray),
                          ),
                          const SizedBox(height: 14),
                          _SettingTextField(
                            controller: _upiIdCtrl,
                            label: 'UPI ID (e.g. yourname@upi)',
                            icon: Icons.account_balance_wallet_outlined,
                            keyboardType: TextInputType.emailAddress,
                            onChanged: (_) => setState(() {}),
                          ),
                          if (_upiIdCtrl.text.trim().isNotEmpty) ...[
                            const SizedBox(height: 16),
                            const Text(
                              'QR Code Preview',
                              style: TextStyle(
                                  fontWeight: FontWeight.w600, fontSize: 13),
                            ),
                            const SizedBox(height: 8),
                            Center(
                              child: Container(
                                decoration: BoxDecoration(
                                  border: Border.all(
                                      color: AppColors.primaryOrange
                                          .withOpacity(0.4)),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                padding: const EdgeInsets.all(8),
                                child: QrImageView(
                                  data:
                                      'upi://pay?pa=${_upiIdCtrl.text.trim()}&pn=Restaurant',
                                  version: QrVersions.auto,
                                  size: 160,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              );
            },
          ),

          // ── Hardware & Printing ───────────────────────────────────────
          _SectionHeader(
              icon: Icons.print_outlined, title: 'Hardware & Printing'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.bluetooth,
                      color: AppColors.primaryOrange),
                  title: const Text('Bluetooth Printer'),
                  subtitle: const Text('Connect via Bluetooth',
                      style: TextStyle(fontSize: 12)),
                  trailing: Switch(
                    value: _bluetoothPrinter,
                    activeColor: AppColors.primaryOrange,
                    onChanged: (v) {
                      setState(() => _bluetoothPrinter = v);
                      _persistBool('bluetooth_printer', v);
                    },
                  ),
                ),
                if (_bluetoothPrinter) ...[
                  const Divider(height: 1, indent: 16, endIndent: 16),
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: DropdownButtonFormField<String>(
                      value: _selectedPrinter,
                      decoration: const InputDecoration(
                        labelText: 'Select Printer',
                        prefixIcon: Icon(Icons.print_outlined),
                      ),
                      items: [
                        'Epson TM-T20III',
                        'Star TSP100',
                        'Bixolon SRP-350III',
                        'Custom VKP80II',
                      ]
                          .map(
                              (p) => DropdownMenuItem(value: p, child: Text(p)))
                          .toList(),
                      onChanged: (v) {
                        setState(() => _selectedPrinter = v!);
                        _persistString('selected_printer', v!);
                      },
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: OutlinedButton.icon(
                      onPressed: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Test print sent!'),
                            backgroundColor: AppColors.accentGreen,
                          ),
                        );
                      },
                      icon: const Icon(Icons.print, size: 18),
                      label: const Text('Print Test Page'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primaryOrange,
                        side: const BorderSide(color: AppColors.primaryOrange),
                        minimumSize: const Size(double.infinity, 44),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 16),

          // ── App Customization ─────────────────────────────────────────
          _SectionHeader(
              icon: Icons.palette_outlined, title: 'App Customization'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.dark_mode_outlined,
                      color: AppColors.primaryOrange),
                  title: const Text('Dark Mode'),
                  subtitle: const Text('Switch to dark theme'),
                  trailing: Switch(
                    value: _darkMode,
                    activeColor: AppColors.primaryOrange,
                    onChanged: (v) {
                      setState(() => _darkMode = v);
                      _persistBool('dark_mode', v);
                      // Apply immediately instead of waiting for the
                      // "SAVE SETTINGS" button so the toggle visibly
                      // does something the moment it's flipped.
                      themeModeNotifier.value =
                          v ? ThemeMode.dark : ThemeMode.light;
                    },
                  ),
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                ListTile(
                  leading: const Icon(Icons.volume_up_outlined,
                      color: AppColors.primaryOrange),
                  title: const Text('Sound Effects'),
                  subtitle: const Text('Beep on item add & notification chime'),
                  trailing: Switch(
                    value: _soundEffects,
                    activeColor: AppColors.primaryOrange,
                    onChanged: (v) {
                      setState(() => _soundEffects = v);
                      _persistBool('sound_effects', v);
                    },
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // ── About ─────────────────────────────────────────────────────
          _SectionHeader(icon: Icons.info_outline, title: 'About'),
          Card(
            child: Column(
              children: [
                const ListTile(
                  leading: Icon(Icons.apps, color: AppColors.primaryOrange),
                  title: Text('App Version'),
                  trailing: Text('v1.0.0',
                      style: TextStyle(color: AppColors.mediumGray)),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // ── Save Button ───────────────────────────────────────────────
          FilledButton(
            onPressed: _savePrefs,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primaryOrange,
              minimumSize: const Size(double.infinity, 52),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('SAVE SETTINGS',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ),

          const SizedBox(height: 24),

          // ── Logout ────────────────────────────────────────────────────
          OutlinedButton.icon(
            onPressed: () => performLogout(context),
            icon: const Icon(Icons.logout, color: AppColors.errorRed),
            label: const Text('Logout',
                style: TextStyle(color: AppColors.errorRed)),
            style: OutlinedButton.styleFrom(
              side: BorderSide(color: AppColors.errorRed.withOpacity(0.5)),
              minimumSize: const Size(double.infinity, 48),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
          ),

          const SizedBox(height: 30),
        ],
      ),
    );
  }
}

// ── Helpers ──────────────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final IconData icon;
  final String title;

  const _SectionHeader({required this.icon, required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.primaryOrange),
          const SizedBox(width: 8),
          Text(
            title,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: AppColors.primaryOrange,
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingTextField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final IconData icon;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;

  const _SettingTextField({
    required this.controller,
    required this.label,
    required this.icon,
    this.keyboardType,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }
}