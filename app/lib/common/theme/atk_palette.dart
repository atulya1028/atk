import 'package:material_ui/material_ui.dart';

/// Shared surface, text, semantic status, and portal accent tokens.
abstract final class AtkPalette {
  // Core neutrals (crisp clinical slate)
  static const ink = Color(0xFF0F172A);
  static const inkSecondary = Color(0xFF334155);
  static const muted = Color(0xFF5B6B82);
  static const subtle = Color(0xFF94A3B8);
  static const canvas = Color(0xFFF4F7FB);
  static const canvasWarm = Color(0xFFF8FAFD);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceSoft = Color(0xFFF1F5F9);
  static const field = Color(0xFFF8FAFC);
  static const outline = Color(0xFFE2E8F0);
  static const fieldOutline = Color(0xFFCBD5E1);

  // Brand & patient sanctuary palette
  static const brand = Color(0xFF4338CA);
  static const brandBright = Color(0xFF4F46E5);
  static const brandDark = Color(0xFF312E81);
  static const brandTint = Color(0xFFEEF2FF);
  static const cyan = Color(0xFF0891B2);
  static const emerald = Color(0xFF059669);

  // Clinical / Doctor portal palette
  static const clinical = Color(0xFF0F766E);
  static const clinicalDark = Color(0xFF115E59);
  static const clinicalInk = Color(0xFF132A34);
  static const clinicalTint = Color(0xFFE6F7F5);

  // Admin executive palette
  static const adminInk = Color(0xFF0B1324);
  static const adminSidebar = Color(0xFF0F172A);
  static const adminSurface = Color(0xFF1E293B);

  // Semantic clinical status tokens
  static const critical = Color(0xFFDC2626);
  static const criticalTint = Color(0xFFFEF2F2);
  static const criticalBorder = Color(0xFFFECACA);

  static const warning = Color(0xFFD97706);
  static const warningTint = Color(0xFFFFFBEB);
  static const warningBorder = Color(0xFFFDE68A);

  static const success = Color(0xFF059669);
  static const successTint = Color(0xFFECFDF5);
  static const successBorder = Color(0xFFA7F3D0);

  static const info = Color(0xFF0284C7);
  static const infoTint = Color(0xFFF0F9FF);
  static const infoBorder = Color(0xFFBAE6FD);

  // Refined layered shadows
  static List<BoxShadow> cardShadow([Color tint = ink]) => [
    BoxShadow(
      color: tint.withValues(alpha: 0.045),
      blurRadius: 16,
      offset: const Offset(0, 6),
    ),
    BoxShadow(
      color: tint.withValues(alpha: 0.025),
      blurRadius: 4,
      offset: const Offset(0, 1),
    ),
  ];

  static List<BoxShadow> elevatedShadow([Color tint = brand]) => [
    BoxShadow(
      color: tint.withValues(alpha: 0.14),
      blurRadius: 28,
      offset: const Offset(0, 12),
    ),
    BoxShadow(
      color: ink.withValues(alpha: 0.04),
      blurRadius: 6,
      offset: const Offset(0, 2),
    ),
  ];

  // Signature portal hero gradients
  static const heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF0F172A), Color(0xFF1E2B6B), Color(0xFF0F5C66)],
  );

  static const patientHeroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF0F172A), Color(0xFF1E293B), Color(0xFF164E63)],
  );

  static const doctorHeroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF0C1E2E), Color(0xFF134E4A), Color(0xFF0F766E)],
  );

  static const adminHeroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF0B1324), Color(0xFF1E1B4B), Color(0xFF312E81)],
  );
}
