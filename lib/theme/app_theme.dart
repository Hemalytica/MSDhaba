import 'dart:convert';
import 'package:flutter/material.dart';

/// Small square veg (green)/non-veg (red) indicator dot shown next to menu
/// item names — the standard Indian restaurant convention of a coloured
/// dot inside a bordered square. Shared by Menu Management, Create Bill
/// and the QR customer menu.
class VegDot extends StatelessWidget {
  final bool isVeg;
  final double size;
  const VegDot({super.key, required this.isVeg, this.size = 12});

  @override
  Widget build(BuildContext context) {
    final color = isVeg ? AppColors.accentGreen : AppColors.errorRed;
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.14),
      decoration: BoxDecoration(
        border: Border.all(color: color, width: 1.2),
        borderRadius: BorderRadius.circular(2),
      ),
      child: Center(
        child: Container(
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
      ),
    );
  }
}

/// Warm, appetizing pastel palette used behind a dish's emoji when it has
/// no photo yet — mirrors the colourful circular badges used by mainstream
/// food-delivery apps instead of one flat grey tint for every dish.
const List<Color> _dishAvatarPalette = [
  Color(0xFFFCE38A), // turmeric yellow
  Color(0xFFF2C18D), // clay tan
  Color(0xFFF6B8A2), // blush peach
  Color(0xFFA8D8E8), // sky blue
  Color(0xFFB7E4C7), // sage green
  Color(0xFFE3B7E0), // soft lavender
  Color(0xFFF6A6A6), // dusty rose
  Color(0xFFC9E4A3), // fresh green
];

/// Deterministic colour for a dish avatar's background — same item always
/// gets the same colour, and different items spread across the palette
/// instead of clustering, purely from a stable string seed (emoji/name).
Color dishAvatarColor(String seed) =>
    _dishAvatarPalette[seed.hashCode.abs() % _dishAvatarPalette.length];

/// Renders a menu item's photo if it has one ([MenuItem.imageBase64]),
/// falling back to its emoji on a themed colour circle otherwise — used
/// everywhere a dish is shown (Menu Management, Create Bill, Table
/// Detail, QR customer menu) so every screen upgrades to real photos
/// automatically once an item has one, with zero changes needed at each
/// call site beyond swapping the old `Text(item.emoji)` for this widget.
class MenuItemAvatar extends StatelessWidget {
  final String? imageBase64;
  final String emoji;
  final double size;
  final double borderRadius;
  final double emojiFontSize;
  // When true, renders as a circle (photo or emoji fallback) — the
  // food-delivery-app look. When false, renders as a rounded square.
  final bool circle;

  const MenuItemAvatar({
    super.key,
    required this.imageBase64,
    required this.emoji,
    this.size = 48,
    this.borderRadius = 10,
    this.emojiFontSize = 24,
    this.circle = false,
  });

  @override
  Widget build(BuildContext context) {
    final b64 = imageBase64;
    final radius = circle ? size / 2 : borderRadius;
    if (b64 != null && b64.isNotEmpty) {
      try {
        return ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: Image.memory(
            base64Decode(b64),
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _emojiFallback(context),
          ),
        );
      } catch (_) {
        return _emojiFallback(context);
      }
    }
    return _emojiFallback(context);
  }

  Widget _emojiFallback(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: circle ? dishAvatarColor(emoji) : AppDynamic.tint(context),
          borderRadius: BorderRadius.circular(circle ? size / 2 : borderRadius),
        ),
        child: Center(
            child: Text(emoji, style: TextStyle(fontSize: emojiFontSize))),
      );
}

class AppColors {
  // Brand colors — same in light & dark
  static const primaryOrange = Color(0xFFFF6B00);
  static const accentGreen = Color(0xFF4CAF50);
  static const errorRed = Color(0xFFE53935);
  static const amber = Color(0xFFFFC107);
  static const primaryBlue = Color(0xFF2196F3);
  static const mediumGray = Color(0xFF757575);
  // Deep maroon used for menu item prices in the Zomato/Swiggy-style QR
  // menu card design — distinct from errorRed, which is reserved for
  // actual error/destructive states.
  static const priceMaroon = Color(0xFFB3261E);
  // Warm cream page background behind the QR menu's card list.
  static const warmCream = Color(0xFFFCF3E6);

  // Light-mode surface colors (kept for backwards compat)
  static const darkGray = Color(0xFF2D2D2D);
  static const lightGray = Color(0xFFF5F5F5);
  static const lightOrange = Color(0xFFFFF3E0);
  static const cardWhite = Color(0xFFFFFFFF);
}

/// Context-aware colors — use these instead of hardcoded AppColors surfaces.
class AppDynamic {
  static bool isDark(BuildContext ctx) =>
      Theme.of(ctx).brightness == Brightness.dark;

  /// Card / panel background
  static Color card(BuildContext ctx) =>
      isDark(ctx) ? const Color(0xFF1E1E1E) : AppColors.cardWhite;

  /// Page / scaffold background
  static Color background(BuildContext ctx) =>
      isDark(ctx) ? const Color(0xFF121212) : AppColors.lightGray;

  /// Subtle tinted background (replaces lightOrange)
  static Color tint(BuildContext ctx) =>
      isDark(ctx) ? const Color(0xFF2A1F10) : AppColors.lightOrange;

  /// Primary text
  static Color textPrimary(BuildContext ctx) =>
      isDark(ctx) ? const Color(0xFFE8E8E8) : AppColors.darkGray;

  /// Secondary / hint text
  static Color textSecondary(BuildContext ctx) =>
      isDark(ctx) ? const Color(0xFF9E9E9E) : AppColors.mediumGray;

  /// Input field fill
  static Color inputFill(BuildContext ctx) =>
      isDark(ctx) ? const Color(0xFF2C2C2C) : AppColors.cardWhite;

  /// Divider
  static Color divider(BuildContext ctx) =>
      isDark(ctx) ? const Color(0xFF2E2E2E) : const Color(0xFFE0E0E0);

  /// Bottom nav background
  static Color bottomNav(BuildContext ctx) =>
      isDark(ctx) ? const Color(0xFF1A1A1A) : AppColors.darkGray;
}

class AppTheme {
  static ThemeData lightTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.primaryOrange,
      primary: AppColors.primaryOrange,
      secondary: AppColors.accentGreen,
      surface: AppColors.cardWhite,
    ),
    scaffoldBackgroundColor: AppColors.lightGray,
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.cardWhite,
      foregroundColor: AppColors.darkGray,
      elevation: 1,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      color: AppColors.cardWhite,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primaryOrange,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        minimumSize: const Size(double.infinity, 52),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.primaryOrange, width: 2),
      ),
      filled: true,
      fillColor: AppColors.cardWhite,
    ),
    bottomNavigationBarTheme: const BottomNavigationBarThemeData(
      backgroundColor: AppColors.darkGray,
      selectedItemColor: AppColors.primaryOrange,
      unselectedItemColor: Colors.white54,
      type: BottomNavigationBarType.fixed,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: AppColors.cardWhite,
      selectedColor: AppColors.primaryOrange,
      labelStyle: const TextStyle(fontSize: 13, color: AppColors.darkGray),
      secondaryLabelStyle:
          const TextStyle(fontSize: 13, color: AppColors.cardWhite),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xFFDDDDDD)),
      ),
    ),
    dividerTheme: const DividerThemeData(color: Color(0xFFE0E0E0)),
    fontFamily: 'Roboto',
  );

  static ThemeData darkTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.primaryOrange,
      brightness: Brightness.dark,
      primary: AppColors.primaryOrange,
      secondary: AppColors.accentGreen,
      surface: const Color(0xFF1E1E1E),
    ),
    scaffoldBackgroundColor: const Color(0xFF121212),
    appBarTheme: const AppBarTheme(
      backgroundColor: Color(0xFF1E1E1E),
      foregroundColor: Color(0xFFE8E8E8),
      elevation: 1,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      color: const Color(0xFF1E1E1E),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primaryOrange,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        minimumSize: const Size(double.infinity, 52),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.primaryOrange, width: 2),
      ),
      filled: true,
      fillColor: const Color(0xFF2C2C2C),
    ),
    bottomNavigationBarTheme: const BottomNavigationBarThemeData(
      backgroundColor: Color(0xFF1A1A1A),
      selectedItemColor: AppColors.primaryOrange,
      unselectedItemColor: Colors.white38,
      type: BottomNavigationBarType.fixed,
    ),
    chipTheme: ChipThemeData(
      selectedColor: AppColors.primaryOrange,
      backgroundColor: const Color(0xFF2C2C2C),
      labelStyle: const TextStyle(fontSize: 13, color: Color(0xFFE8E8E8)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    dividerTheme: const DividerThemeData(color: Color(0xFF2E2E2E)),
    textTheme: const TextTheme(
      bodyLarge: TextStyle(color: Color(0xFFE8E8E8)),
      bodyMedium: TextStyle(color: Color(0xFFE8E8E8)),
      bodySmall: TextStyle(color: Color(0xFF9E9E9E)),
      titleMedium: TextStyle(color: Color(0xFFE8E8E8)),
      titleLarge: TextStyle(color: Color(0xFFE8E8E8)),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) =>
          s.contains(WidgetState.selected) ? AppColors.primaryOrange : null),
    ),
    fontFamily: 'Roboto',
  );
}
