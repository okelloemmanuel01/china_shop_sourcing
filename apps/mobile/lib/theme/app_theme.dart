import 'package:flutter/material.dart';
import 'pikup_colors.dart';

class AppTheme {
  static const seedColor = PikUpPalette.brand;

  static ThemeData light({Color? seedColor}) {
    final accent = seedColor ?? PikUpPalette.brand;
    final scheme = ColorScheme.fromSeed(seedColor: accent);
    final pikup = PikUpColors.forAccent(accent, isDark: false);

    return ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      brightness: Brightness.light,
      extensions: [pikup],
      scaffoldBackgroundColor: Colors.grey.shade50,
      appBarTheme: AppBarTheme(
        backgroundColor: accent,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      textTheme: const TextTheme(
        bodyLarge: TextStyle(color: Colors.black87),
        bodyMedium: TextStyle(color: Colors.black87),
        bodySmall: TextStyle(color: Color(0xFF757575)),
        titleLarge: TextStyle(color: Colors.black87, fontWeight: FontWeight.bold),
        titleMedium: TextStyle(color: Colors.black87, fontWeight: FontWeight.w600),
      ),
      iconTheme: const IconThemeData(color: Color(0xFF616161)),
      dividerTheme: DividerThemeData(color: Colors.grey.shade300),
      listTileTheme: ListTileThemeData(
        iconColor: accent,
        textColor: Colors.black87,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: accent, width: 2),
        ),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: Colors.white,
        selectedItemColor: accent,
        unselectedItemColor: Colors.grey.shade500,
        type: BottomNavigationBarType.fixed,
        elevation: 8,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? accent : null,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? accent.withOpacity(0.4)
              : null,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: accent,
        foregroundColor: Colors.white,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: accent,
        contentTextStyle: const TextStyle(color: Colors.white),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: accent.withOpacity(0.1),
        labelStyle: TextStyle(color: accent),
        side: BorderSide.none,
      ),
    );
  }

  static ThemeData dark({Color? seedColor}) {
    final accent = seedColor ?? PikUpPalette.brand;
    const orangeBright = PikUpPalette.orangeBright;
    const orangeSoft = PikUpPalette.orangeSoft;
    const orangeMuted = PikUpPalette.orangeMuted;
    const black = PikUpPalette.black;
    const blackSurface = PikUpPalette.blackSurface;
    const blackCard = PikUpPalette.blackCard;
    const blackBorder = PikUpPalette.blackBorder;

    final isNearBlack = accent.computeLuminance() < 0.08;
    final displayAccent = isNearBlack ? Colors.white : accent;
    final accentLight = isNearBlack
        ? Colors.white70
        : Color.lerp(accent, Colors.white, 0.22)!;
    final accentDeep = isNearBlack
        ? const Color(0xFF1A1A1A)
        : Color.lerp(accent, Colors.black, 0.28)!;
    final onAccent = isNearBlack ? black : Colors.white;

    final scheme = ColorScheme(
      brightness: Brightness.dark,
      primary: displayAccent,
      onPrimary: onAccent,
      primaryContainer: accentDeep,
      onPrimaryContainer: Colors.white,
      secondary: accentLight,
      onSecondary: black,
      secondaryContainer: PikUpPalette.blackElevated,
      onSecondaryContainer: Colors.white,
      tertiary: PikUpPalette.darkGrayLight,
      onTertiary: Colors.white,
      error: Color(0xFFFF5252),
      onError: black,
      surface: blackSurface,
      onSurface: Colors.white,
      onSurfaceVariant: Colors.white70,
      outline: isNearBlack ? const Color(0xFF333333) : blackBorder,
      outlineVariant: PikUpPalette.darkGray,
      shadow: black,
      scrim: black,
      inverseSurface: Colors.white,
      onInverseSurface: black,
      inversePrimary: accent,
      surfaceTint: accent,
    );

    final pikup = PikUpColors.forAccent(accent, isDark: true);

    return ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      brightness: Brightness.dark,
      extensions: [pikup],
      scaffoldBackgroundColor: black,
      appBarTheme: const AppBarTheme(
        backgroundColor: blackSurface,
        foregroundColor: orangeBright,
        elevation: 0,
        iconTheme: IconThemeData(color: orangeBright),
        titleTextStyle: TextStyle(
          color: orangeSoft,
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
      ),
      cardTheme: CardThemeData(
        color: blackCard,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: blackBorder, width: 1),
        ),
      ),
      textTheme: const TextTheme(
        displayLarge: TextStyle(color: orangeSoft),
        displayMedium: TextStyle(color: orangeSoft),
        displaySmall: TextStyle(color: orangeSoft),
        headlineLarge: TextStyle(color: orangeSoft, fontWeight: FontWeight.bold),
        headlineMedium: TextStyle(color: orangeSoft, fontWeight: FontWeight.bold),
        headlineSmall: TextStyle(color: orangeBright, fontWeight: FontWeight.bold),
        titleLarge: TextStyle(color: orangeSoft, fontWeight: FontWeight.bold),
        titleMedium: TextStyle(color: orangeBright, fontWeight: FontWeight.w600),
        titleSmall: TextStyle(color: orangeBright, fontWeight: FontWeight.w600),
        bodyLarge: TextStyle(color: orangeSoft),
        bodyMedium: TextStyle(color: orangeSoft),
        bodySmall: TextStyle(color: orangeMuted),
        labelLarge: TextStyle(color: orangeBright, fontWeight: FontWeight.bold),
        labelMedium: TextStyle(color: orangeMuted),
        labelSmall: TextStyle(color: PikUpPalette.orangeDim),
      ),
      iconTheme: const IconThemeData(color: orangeBright),
      dividerTheme: const DividerThemeData(color: blackBorder, thickness: 1),
      listTileTheme: ListTileThemeData(
        iconColor: accent,
        textColor: orangeSoft,
        titleTextStyle: TextStyle(color: orangeSoft, fontWeight: FontWeight.w600),
        subtitleTextStyle: TextStyle(color: orangeMuted),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: blackCard,
        labelStyle: const TextStyle(color: orangeMuted),
        hintStyle: const TextStyle(color: PikUpPalette.orangeDim),
        prefixIconColor: accent,
        suffixIconColor: orangeMuted,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: blackBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: accent, width: 2),
        ),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: blackSurface,
        selectedItemColor: orangeBright,
        unselectedItemColor: PikUpPalette.orangeDim,
        type: BottomNavigationBarType.fixed,
        elevation: 0,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: blackSurface,
        indicatorColor: accent.withOpacity(0.2),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(color: orangeBright, fontSize: 12);
          }
          return const TextStyle(color: PikUpPalette.orangeDim, fontSize: 12);
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: orangeBright);
          }
          return const IconThemeData(color: PikUpPalette.orangeDim);
        }),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? orangeBright : PikUpPalette.orangeDim,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? accent.withOpacity(0.5)
              : blackCard,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? accent : blackCard,
        ),
        checkColor: WidgetStateProperty.all(black),
        side: const BorderSide(color: blackBorder),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? accent : PikUpPalette.orangeDim,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: black,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: orangeBright),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: orangeBright,
          side: BorderSide(color: accent),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: accent,
        foregroundColor: black,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: accent,
        linearTrackColor: blackCard,
        circularTrackColor: blackCard,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: blackCard,
        contentTextStyle: const TextStyle(color: orangeSoft),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: blackBorder),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: blackCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: blackBorder),
        ),
        titleTextStyle: const TextStyle(
          color: orangeSoft,
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
        contentTextStyle: const TextStyle(color: orangeMuted),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: blackCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: blackBorder),
        ),
        textStyle: const TextStyle(color: orangeSoft),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: accent.withOpacity(0.15),
        labelStyle: const TextStyle(color: orangeBright),
        side: const BorderSide(color: blackBorder),
        deleteIconColor: orangeMuted,
      ),
      drawerTheme: const DrawerThemeData(
        backgroundColor: blackSurface,
        scrimColor: Color(0xCC000000),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: orangeBright,
        unselectedLabelColor: PikUpPalette.orangeDim,
        indicatorColor: accent,
        dividerColor: blackBorder,
      ),
      badgeTheme: BadgeThemeData(
        backgroundColor: accent,
        textColor: black,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: blackCard,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: blackBorder),
        ),
        textStyle: const TextStyle(color: orangeSoft),
      ),
    );
  }
}
