import 'package:atk/common/theme/atk_palette.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/link.dart';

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

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.18),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: Image.asset(
        'assets/icons/${illustration.name}.png',
        excludeFromSemantics: true,
      ),
    );
  }
}

enum FlaticonArtist {
  pickolab('Pickolab Studio', 'authors/pickolab-studio'),
  assia('Assia Benkerroum', 'free-icon/medical-report_8852627'),
  designView('Design View', 'free-icon/verified-shield_16416127'),
  roundicons('Roundicons', 'free-icon/left-arrow_467173');

  const FlaticonArtist(this.displayName, this.sourcePath);

  final String displayName;
  final String sourcePath;
}

class FlaticonCredit extends StatelessWidget {
  const FlaticonCredit({super.key, this.artist = FlaticonArtist.pickolab});

  final FlaticonArtist artist;

  @override
  Widget build(BuildContext context) {
    return Center(
      widthFactor: 1,
      child: Link(
        uri: Uri.https('www.flaticon.com', '/${artist.sourcePath}'),
        target: LinkTarget.blank,
        builder: (context, followLink) => TextButton(
          onPressed: followLink,
          style: TextButton.styleFrom(
            foregroundColor: AtkPalette.muted,
            textStyle: const TextStyle(fontSize: 12),
          ),
          child: Text(
            'Icons by ${artist.displayName} on Flaticon',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
