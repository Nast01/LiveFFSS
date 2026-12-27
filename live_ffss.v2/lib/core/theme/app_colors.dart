import 'package:flutter/painting.dart';

/// Les couleurs de la maquette « FFSS LIVE — visualisation ».
abstract final class AppColors {
  static const navy = Color(0xFF13285E);
  static const navyRaised = Color(0xFF2B3D70);
  static const blue = Color(0xFF1E3F8F);
  static const yellow = Color(0xFFFFCC00);
  static const red = Color(0xFFDC2626);
  static const background = Color(0xFFF3F5F9);
  static const surface = Color(0xFFFFFFFF);
  static const border = Color(0xFFE2E6EE);
  static const textPrimary = Color(0xFF0F1B3D);
  static const textSecondary = Color(0xFF5B6478);
  static const flatWaterBackground = Color(0xFFE3E9F7);
  static const flatWaterText = Color(0xFF1E3A8A);
  static const coastalBackground = Color(0xFFE2F3EA);
  static const coastalText = Color(0xFF17643B);
  static const dateBox = Color(0xFFEEF2F9);

  /// « EN DIRECT » sur le Programme : un rouge doux, le liseré jaune et la
  /// bordure marine disant déjà l'épreuve en cours.
  static const liveSoftBackground = Color(0xFFFDECEC);
  static const liveSoftText = Color(0xFFB91C1C);
  static const muted = Color(0xFF9AA3B5);

  /// Des données du Live qui vieillissent, sur l'en-tête marine.
  static const staleOnNavy = Color(0xFFFFB74D);
}
