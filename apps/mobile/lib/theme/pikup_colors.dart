import 'package:flutter/material.dart';

/// China Shop Sourcing brand palette — red (#E53935), matching the live site.
class PikUpPalette {
  static const brand = Color(0xFFE53935);
  static const purple = brand;
  static const purpleLight = Color(0xFFC62828);

  static const orange = Color(0xFFE06020);
  static const orangeBright = Color(0xFFF09838);
  static const orangeSoft = Color(0xFFF4B06A);
  static const orangeMuted = Color(0xFFB84C18);
  static const orangeDim = Color(0xFF8A3912);
  static const orangeDeep = Color(0xFFC4541C);

  static const darkGray = Color(0xFF424242);
  static const darkGrayLight = Color(0xFF616161);
  static const darkGrayDeep = Color(0xFF2D2D2D);

  static const black = Color(0xFF000000);
  static const blackSurface = Color(0xFF0A0A0A);
  static const blackElevated = Color(0xFF121212);
  static const blackCard = Color(0xFF161616);
  static const blackBorder = Color(0xFF2A2A2A);
}

@immutable
class PikUpColors extends ThemeExtension<PikUpColors> {
  final Color accent;
  final Color accentLight;
  final Color onAccent;
  final Color card;
  final Color cardBorder;
  final Color textPrimary;
  final Color textSecondary;
  final Color textOnHero;
  final Color heroStart;
  final Color heroEnd;
  final Color surfaceMuted;
  final Color iconMuted;
  final Color bottomNavBg;
  final Color bottomNavSelected;
  final Color bottomNavUnselected;
  final LinearGradient heroGradient;
  final LinearGradient accentGradient;

  const PikUpColors({
    required this.accent,
    required this.accentLight,
    required this.onAccent,
    required this.card,
    required this.cardBorder,
    required this.textPrimary,
    required this.textSecondary,
    required this.textOnHero,
    required this.heroStart,
    required this.heroEnd,
    required this.surfaceMuted,
    required this.iconMuted,
    required this.bottomNavBg,
    required this.bottomNavSelected,
    required this.bottomNavUnselected,
    required this.heroGradient,
    required this.accentGradient,
  });

  factory PikUpColors.forAccent(Color accent, {required bool isDark}) {
    final isNearBlack = accent.computeLuminance() < 0.08;
    final accentLight = isNearBlack
        ? const Color(0xFF424242)
        : Color.lerp(accent, Colors.white, 0.22)!;
    final accentDeep = isNearBlack
        ? const Color(0xFF1A1A1A)
        : Color.lerp(accent, Colors.black, 0.28)!;
    final onAccent = isNearBlack ? Colors.white : (isDark ? PikUpPalette.black : Colors.white);

    if (isDark) {
      return PikUpColors(
        accent: isNearBlack ? Colors.white : accent,
        accentLight: isNearBlack ? Colors.white70 : accentLight,
        onAccent: isNearBlack ? PikUpPalette.black : onAccent,
        card: PikUpPalette.blackCard,
        cardBorder: isNearBlack ? const Color(0xFF333333) : PikUpPalette.blackBorder,
        textPrimary: Colors.white,
        textSecondary: Colors.white70,
        textOnHero: Colors.white,
        heroStart: PikUpPalette.black,
        heroEnd: accentDeep,
        surfaceMuted: PikUpPalette.blackElevated,
        iconMuted: Colors.white54,
        bottomNavBg: PikUpPalette.blackSurface,
        bottomNavSelected: Colors.white,
        bottomNavUnselected: Colors.white54,
        heroGradient: LinearGradient(
          colors: [PikUpPalette.black, accentDeep],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        accentGradient: LinearGradient(
          colors: isNearBlack
              ? [const Color(0xFF1A1A1A), const Color(0xFF333333)]
              : [accentDeep, accent],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      );
    }

    return PikUpColors(
      accent: accent,
      accentLight: accentLight,
      onAccent: Colors.white,
      card: Colors.white,
      cardBorder: Colors.transparent,
      textPrimary: Colors.black87,
      textSecondary: const Color(0xFF757575),
      textOnHero: Colors.white,
      heroStart: accent,
      heroEnd: accentDeep,
      surfaceMuted: isNearBlack
          ? const Color(0xFFF5F5F5)
          : Color.lerp(accent, Colors.white, 0.92)!,
      iconMuted: const Color(0xFF9E9E9E),
      bottomNavBg: Colors.white,
      bottomNavSelected: accent,
      bottomNavUnselected: const Color(0xFF9E9E9E),
      heroGradient: LinearGradient(
        colors: [accent, accentDeep],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      accentGradient: LinearGradient(
        colors: [accent, accentLight],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
    );
  }

  factory PikUpColors.light() =>
      PikUpColors.forAccent(PikUpPalette.brand, isDark: false);

  factory PikUpColors.dark() =>
      PikUpColors.forAccent(PikUpPalette.brand, isDark: true);

  static PikUpColors of(BuildContext context) {
    return Theme.of(context).extension<PikUpColors>() ?? PikUpColors.light();
  }

  @override
  PikUpColors copyWith({
    Color? accent,
    Color? accentLight,
    Color? onAccent,
    Color? card,
    Color? cardBorder,
    Color? textPrimary,
    Color? textSecondary,
    Color? textOnHero,
    Color? heroStart,
    Color? heroEnd,
    Color? surfaceMuted,
    Color? iconMuted,
    Color? bottomNavBg,
    Color? bottomNavSelected,
    Color? bottomNavUnselected,
    LinearGradient? heroGradient,
    LinearGradient? accentGradient,
  }) {
    return PikUpColors(
      accent: accent ?? this.accent,
      accentLight: accentLight ?? this.accentLight,
      onAccent: onAccent ?? this.onAccent,
      card: card ?? this.card,
      cardBorder: cardBorder ?? this.cardBorder,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textOnHero: textOnHero ?? this.textOnHero,
      heroStart: heroStart ?? this.heroStart,
      heroEnd: heroEnd ?? this.heroEnd,
      surfaceMuted: surfaceMuted ?? this.surfaceMuted,
      iconMuted: iconMuted ?? this.iconMuted,
      bottomNavBg: bottomNavBg ?? this.bottomNavBg,
      bottomNavSelected: bottomNavSelected ?? this.bottomNavSelected,
      bottomNavUnselected: bottomNavUnselected ?? this.bottomNavUnselected,
      heroGradient: heroGradient ?? this.heroGradient,
      accentGradient: accentGradient ?? this.accentGradient,
    );
  }

  @override
  PikUpColors lerp(ThemeExtension<PikUpColors>? other, double t) {
    if (other is! PikUpColors) return this;
    return PikUpColors(
      accent: Color.lerp(accent, other.accent, t)!,
      accentLight: Color.lerp(accentLight, other.accentLight, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      card: Color.lerp(card, other.card, t)!,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textOnHero: Color.lerp(textOnHero, other.textOnHero, t)!,
      heroStart: Color.lerp(heroStart, other.heroStart, t)!,
      heroEnd: Color.lerp(heroEnd, other.heroEnd, t)!,
      surfaceMuted: Color.lerp(surfaceMuted, other.surfaceMuted, t)!,
      iconMuted: Color.lerp(iconMuted, other.iconMuted, t)!,
      bottomNavBg: Color.lerp(bottomNavBg, other.bottomNavBg, t)!,
      bottomNavSelected: Color.lerp(bottomNavSelected, other.bottomNavSelected, t)!,
      bottomNavUnselected: Color.lerp(bottomNavUnselected, other.bottomNavUnselected, t)!,
      heroGradient: LinearGradient.lerp(heroGradient, other.heroGradient, t)!,
      accentGradient: LinearGradient.lerp(accentGradient, other.accentGradient, t)!,
    );
  }
}

extension PikUpThemeContext on BuildContext {
  PikUpColors get pikup => PikUpColors.of(this);
  bool get isDarkMode => Theme.of(this).brightness == Brightness.dark;

  BoxDecoration get pikupCardDecoration {
    final c = pikup;
    return BoxDecoration(
      color: c.card,
      borderRadius: BorderRadius.circular(16),
      border: isDarkMode ? Border.all(color: c.cardBorder) : null,
      boxShadow: isDarkMode
          ? null
          : [
              BoxShadow(
                color: Colors.grey.withOpacity(0.1),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
    );
  }
}
