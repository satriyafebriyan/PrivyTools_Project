import 'package:flutter/material.dart';

/// Semantic color tokens for PrivyTools across Dark Mode and Light Mode.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.background,
    required this.surface,
    required this.surfaceElevated,
    required this.border,
    required this.primary,
    required this.onPrimary,
    required this.primaryContainer,
    required this.secondary,
    required this.onSecondary,
    required this.secondaryContainer,
    required this.textPrimary,
    required this.textSecondary,
    required this.localBadgeBg,
    required this.localBadgeFg,
    required this.cloudBadgeBg,
    required this.cloudBadgeFg,
    required this.heroGradientStart,
    required this.heroGradientEnd,
  });

  final Color background;
  final Color surface;
  final Color surfaceElevated;
  final Color border;
  final Color primary;
  final Color onPrimary;
  final Color primaryContainer;
  final Color secondary;
  final Color onSecondary;
  final Color secondaryContainer;
  final Color textPrimary;
  final Color textSecondary;
  final Color localBadgeBg;
  final Color localBadgeFg;
  final Color cloudBadgeBg;
  final Color cloudBadgeFg;
  final Color heroGradientStart;
  final Color heroGradientEnd;

  /// Deep navy & dark blue-gray palette with cobalt blue and teal accents.
  static const AppPalette dark = AppPalette(
    background: Color(0xFF0B1120),
    surface: Color(0xFF131C31),
    surfaceElevated: Color(0xFF1B2742),
    border: Color(0xFF273452),
    primary: Color(0xFF3B82F6),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFF1D3461),
    secondary: Color(0xFF14B8A6),
    onSecondary: Color(0xFF042F2E),
    secondaryContainer: Color(0xFF113B3D),
    textPrimary: Color(0xFFF1F5F9),
    textSecondary: Color(0xFF94A3B8),
    localBadgeBg: Color(0x2414B8A6),
    localBadgeFg: Color(0xFF2DD4BF),
    cloudBadgeBg: Color(0x293B82F6),
    cloudBadgeFg: Color(0xFF93C5FD),
    heroGradientStart: Color(0xFF14203B),
    heroGradientEnd: Color(0xFF1A2D54),
  );

  /// Purposefully designed Light Mode: clean off-white canvas, pure white cards,
  /// deep slate-navy ink, and cobalt blue accents.
  static const AppPalette light = AppPalette(
    background: Color(0xFFF6F8FC),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFF1F5F9),
    border: Color(0xFFE2E8F0),
    primary: Color(0xFF2563EB),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFE0ECFF),
    secondary: Color(0xFF0D9488),
    onSecondary: Color(0xFFFFFFFF),
    secondaryContainer: Color(0xFFCCFBF1),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF64748B),
    localBadgeBg: Color(0xFFCCFBF1),
    localBadgeFg: Color(0xFF0F766E),
    cloudBadgeBg: Color(0xFFE0ECFF),
    cloudBadgeFg: Color(0xFF1D4ED8),
    heroGradientStart: Color(0xFFF4F8FF),
    heroGradientEnd: Color(0xFFE1EDFF),
  );

  @override
  AppPalette copyWith({
    Color? background,
    Color? surface,
    Color? surfaceElevated,
    Color? border,
    Color? primary,
    Color? onPrimary,
    Color? primaryContainer,
    Color? secondary,
    Color? onSecondary,
    Color? secondaryContainer,
    Color? textPrimary,
    Color? textSecondary,
    Color? localBadgeBg,
    Color? localBadgeFg,
    Color? cloudBadgeBg,
    Color? cloudBadgeFg,
    Color? heroGradientStart,
    Color? heroGradientEnd,
  }) {
    return AppPalette(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      border: border ?? this.border,
      primary: primary ?? this.primary,
      onPrimary: onPrimary ?? this.onPrimary,
      primaryContainer: primaryContainer ?? this.primaryContainer,
      secondary: secondary ?? this.secondary,
      onSecondary: onSecondary ?? this.onSecondary,
      secondaryContainer: secondaryContainer ?? this.secondaryContainer,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      localBadgeBg: localBadgeBg ?? this.localBadgeBg,
      localBadgeFg: localBadgeFg ?? this.localBadgeFg,
      cloudBadgeBg: cloudBadgeBg ?? this.cloudBadgeBg,
      cloudBadgeFg: cloudBadgeFg ?? this.cloudBadgeFg,
      heroGradientStart: heroGradientStart ?? this.heroGradientStart,
      heroGradientEnd: heroGradientEnd ?? this.heroGradientEnd,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      background: Color.lerp(background, other.background, t) ?? background,
      surface: Color.lerp(surface, other.surface, t) ?? surface,
      surfaceElevated:
          Color.lerp(surfaceElevated, other.surfaceElevated, t) ??
          surfaceElevated,
      border: Color.lerp(border, other.border, t) ?? border,
      primary: Color.lerp(primary, other.primary, t) ?? primary,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t) ?? onPrimary,
      primaryContainer:
          Color.lerp(primaryContainer, other.primaryContainer, t) ??
          primaryContainer,
      secondary: Color.lerp(secondary, other.secondary, t) ?? secondary,
      onSecondary: Color.lerp(onSecondary, other.onSecondary, t) ?? onSecondary,
      secondaryContainer:
          Color.lerp(secondaryContainer, other.secondaryContainer, t) ??
          secondaryContainer,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t) ?? textPrimary,
      textSecondary:
          Color.lerp(textSecondary, other.textSecondary, t) ?? textSecondary,
      localBadgeBg:
          Color.lerp(localBadgeBg, other.localBadgeBg, t) ?? localBadgeBg,
      localBadgeFg:
          Color.lerp(localBadgeFg, other.localBadgeFg, t) ?? localBadgeFg,
      cloudBadgeBg:
          Color.lerp(cloudBadgeBg, other.cloudBadgeBg, t) ?? cloudBadgeBg,
      cloudBadgeFg:
          Color.lerp(cloudBadgeFg, other.cloudBadgeFg, t) ?? cloudBadgeFg,
      heroGradientStart:
          Color.lerp(heroGradientStart, other.heroGradientStart, t) ??
          heroGradientStart,
      heroGradientEnd:
          Color.lerp(heroGradientEnd, other.heroGradientEnd, t) ??
          heroGradientEnd,
    );
  }
}

extension AppPaletteContext on BuildContext {
  /// Convenience getter for the active [AppPalette] theme extension.
  AppPalette get palette =>
      Theme.of(this).extension<AppPalette>() ?? AppPalette.dark;
}
