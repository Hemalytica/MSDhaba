import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/auth_service.dart';
import '../services/push_notification_service.dart';
import '../theme/app_theme.dart';
import 'create_bill_screen.dart';
import 'dashboard_screen.dart';
import 'feedback_screen.dart';
import 'kitchen_screen.dart';
import 'login_screen.dart';
import 'menu_management_screen.dart';
import 'order_history_screen.dart';
import 'qr_codes_screen.dart';
import 'reports_screen.dart';
import 'settings_screen.dart';
import 'table_management_screen.dart';
import 'waiter_screen.dart';

class _NavEntry {
  final String perm;
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final Widget Function() build;
  const _NavEntry({
    required this.perm,
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.build,
  });
}

/// Candidate bottom-nav tabs, in priority order. Only the ones the
/// signed-in role has permission for are actually shown.
final List<_NavEntry> _candidateTabs = [
  _NavEntry(
    perm: Perm.dashboard,
    icon: Icons.dashboard_outlined,
    activeIcon: Icons.dashboard,
    label: 'Dashboard',
    build: () => const DashboardScreen(),
  ),
  _NavEntry(
    perm: Perm.tables,
    icon: Icons.table_restaurant_outlined,
    activeIcon: Icons.table_restaurant,
    label: 'Tables',
    build: () => const TableManagementScreen(),
  ),
  _NavEntry(
    perm: Perm.kitchen,
    icon: Icons.soup_kitchen_outlined,
    activeIcon: Icons.soup_kitchen,
    label: 'Kitchen',
    build: () => const KitchenDisplayScreen(),
  ),
  _NavEntry(
    perm: Perm.bill,
    icon: Icons.add_circle_outline,
    activeIcon: Icons.add_circle,
    label: 'Bill',
    build: () => const CreateBillScreen(),
  ),
  _NavEntry(
    perm: Perm.orders,
    icon: Icons.receipt_long_outlined,
    activeIcon: Icons.receipt_long,
    label: 'Orders',
    build: () => const OrderHistoryScreen(),
  ),
];

class _MoreEntry {
  final String perm;
  final IconData icon;
  final String label;
  final WidgetBuilder builder;
  const _MoreEntry(this.perm, this.icon, this.label, this.builder);
}

final List<_MoreEntry> _moreEntries = [
  _MoreEntry(Perm.waiter, Icons.room_service_outlined, 'Waiter App',
      (_) => const WaiterScreen()),
  _MoreEntry(Perm.qr, Icons.qr_code_2_outlined, 'QR Codes',
      (_) => const QrCodesScreen()),
  _MoreEntry(
      Perm.reports, Icons.bar_chart, 'Reports', (_) => const ReportsScreen()),
  _MoreEntry(Perm.menu, Icons.restaurant_menu, 'Menu Management',
      (_) => const MenuManagementScreen()),
  _MoreEntry(Perm.feedback, Icons.star_outline, 'Customer Feedback',
      (_) => const FeedbackScreen()),
  _MoreEntry(Perm.settings, Icons.settings_outlined, 'Settings',
      (_) => const SettingsScreen()),
];

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _currentIndex = 0;
  bool _pushInitDone = false;

  Future<void> _signOutDisabled() async {
    await FirebaseAuth.instance.signOut();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('remember_me', false);
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content:
            Text('Your account has been disabled. Contact your administrator.'),
        backgroundColor: AppColors.errorRed,
      ),
    );
  }

  void _showMoreSheet(BuildContext context, List<_MoreEntry> items) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Text('More',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ),
            for (final e in items)
              ListTile(
                leading: Icon(e.icon),
                title: Text(e.label),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(
                      context, MaterialPageRoute(builder: e.builder));
                },
              ),
            if (items.isNotEmpty) const Divider(height: 1),
            // Logout is always available here regardless of role/permissions,
            // since some roles (Waiter, Kitchen, Inventory) don't have
            // Settings or Dashboard access and would otherwise have no way
            // to sign out of the app.
            ListTile(
              leading: const Icon(Icons.logout, color: Colors.red),
              title: const Text('Logout', style: TextStyle(color: Colors.red)),
              onTap: () {
                Navigator.pop(ctx);
                performLogout(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: AuthService.instance.loading,
      builder: (context, loading, __) {
        return ValueListenableBuilder<AppUser?>(
          valueListenable: AuthService.instance.currentUser,
          builder: (context, user, __) {
            if (loading ||
                (user == null && FirebaseAuth.instance.currentUser != null)) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }
            if (user == null) {
              // No Firebase session at all — shouldn't normally land here,
              // but fail safe back to Login rather than showing a blank app.
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  Navigator.pushAndRemoveUntil(
                    context,
                    MaterialPageRoute(builder: (_) => const LoginScreen()),
                    (_) => false,
                  );
                }
              });
              return const Scaffold(body: SizedBox.shrink());
            }
            if (!user.active) {
              WidgetsBinding.instance
                  .addPostFrameCallback((_) => _signOutDisabled());
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }

            if (!_pushInitDone) {
              _pushInitDone = true;
              PushNotificationService.instance.init();
            }

            final tabs = _candidateTabs.where((t) => user.can(t.perm)).toList();
            final more = _moreEntries.where((m) => user.can(m.perm)).toList();

            return _buildShell(context, tabs, more);
          },
        );
      },
    );
  }

  Widget _buildShell(
      BuildContext context, List<_NavEntry> tabs, List<_MoreEntry> more) {
    // Build the final list of bottom-nav destinations: permitted tabs plus
    // a trailing "More" entry. "More" is always shown now because it always
    // contains at least the Logout option, even for roles with no other
    // permission-gated entries (Waiter, Kitchen, Inventory).
    const hasMore = true;
    final totalItems = tabs.length + 1;

    if (totalItems == 0) {
      // No permissions matched anything (shouldn't happen for known
      // roles, but guards against a misconfigured account).
      return Scaffold(
        appBar: AppBar(title: const Text('MSDhaba')),
        body: const Center(
          child: Text(
              'No screens are available for your account yet.\n'
              'Ask an Owner/Admin to assign you a role.',
              textAlign: TextAlign.center),
        ),
      );
    }

    if (totalItems < 2) {
      // BottomNavigationBar requires at least 2 destinations — fall back
      // to a single full-screen view (e.g. Kitchen-only staff) with a
      // simple app bar offering Logout / the "More" menu if present.
      final only = tabs.isNotEmpty ? tabs.first : null;
      return Scaffold(
        body: only?.build() ??
            Center(
              child: ElevatedButton(
                onPressed: () => _showMoreSheet(context, more),
                child: const Text('Open Menu'),
              ),
            ),
        floatingActionButton: hasMore
            ? FloatingActionButton(
                onPressed: () => _showMoreSheet(context, more),
                child: const Icon(Icons.menu),
              )
            : null,
      );
    }

    if (_currentIndex >= totalItems) _currentIndex = 0;

    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: [
          for (final t in tabs) t.build(),
          if (hasMore) const SizedBox.shrink(), // placeholder index for More
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (i) {
          if (hasMore && i == tabs.length) {
            _showMoreSheet(context, more);
            return;
          }
          setState(() => _currentIndex = i);
        },
        backgroundColor: AppDynamic.bottomNav(context),
        selectedItemColor: AppColors.primaryOrange,
        unselectedItemColor: Colors.white54,
        type: BottomNavigationBarType.fixed,
        selectedFontSize: 11,
        unselectedFontSize: 10,
        items: [
          for (final t in tabs)
            BottomNavigationBarItem(
              icon: Icon(t.icon),
              activeIcon: Icon(t.activeIcon),
              label: t.label,
            ),
          if (hasMore)
            const BottomNavigationBarItem(
              icon: Icon(Icons.more_horiz),
              activeIcon: Icon(Icons.more_horiz),
              label: 'More',
            ),
        ],
      ),
    );
  }
}
