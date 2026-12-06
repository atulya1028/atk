import 'package:atk/common/theme/atk_palette.dart';
import 'package:atk/common/widgets/atk_copyable_icon.dart';
import 'package:material_ui/material_ui.dart';

enum AtkPortalIllustration { patient, doctor, admin, assessment, support }

class AtkPortalArt extends StatelessWidget {
  const AtkPortalArt({
    super.key,
    required this.illustration,
    this.size = 56,
    this.backgroundColor = AtkPalette.brandTint,
  });

  final AtkPortalIllustration illustration;
  final double size;
  final Color backgroundColor;

  String get _copySymbol => switch (illustration) {
    AtkPortalIllustration.patient => '🧑',
    AtkPortalIllustration.doctor => '🩺',
    AtkPortalIllustration.admin => '🛡️',
    AtkPortalIllustration.assessment => '📋',
    AtkPortalIllustration.support => '🤝',
  };

  @override
  Widget build(BuildContext context) {
    return AtkCopyableGlyph(
      symbol: _copySymbol,
      child: Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(size * 0.17),
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(size * 0.28),
          border: Border.all(color: AtkPalette.outline.withValues(alpha: 0.9)),
          boxShadow: [
            BoxShadow(
              color: AtkPalette.ink.withValues(alpha: 0.05),
              blurRadius: size * 0.22,
              offset: Offset(0, size * 0.08),
            ),
          ],
        ),
        child: Image.asset(
          'assets/icons/${illustration.name}.png',
          excludeFromSemantics: true,
        ),
      ),
    );
  }
}
