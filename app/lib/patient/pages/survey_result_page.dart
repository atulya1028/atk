import 'package:atk/common/theme/atk_palette.dart';
import 'package:material_ui/material_ui.dart';
import 'package:atk/common/widgets/back_navigation_button.dart';
import 'package:atk/common/widgets/lottie_progress_widgets.dart';
import 'package:atk/patient/widgets/responsive_content.dart';

class ResultArgs {
  const ResultArgs({
    required this.score,
    required this.unlockScore,
    required this.isInitial,
    this.isMental = false,
  });
  final int score;
  final int unlockScore;
  final bool isInitial;
  final bool isMental;
}

class SurveyResultPage extends StatelessWidget {
  const SurveyResultPage({super.key, required this.args});
  final ResultArgs args;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AtkPalette.canvas,
    appBar: AppBar(
      leading: const Center(
        child: BackNavigationButton(fallbackRoute: '/home'),
      ),
      title: const Text('Assessment Result', style: TextStyle(fontWeight: FontWeight.w700)),
    ),
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ResponsiveContent(
          maxWidth: 540,
          child: Container(
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AtkPalette.outline),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x0A0F172A),
                  blurRadius: 20,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const LottieSuccessBadge(size: 88),
                const SizedBox(height: 24),
                Text(
                  args.isMental
                      ? 'Mental Health Evaluation'
                      : 'Clinical Score: ${args.score}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: AtkPalette.ink,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  args.isMental
                      ? 'Thank you for completing the mental health check-in. Your responses have been securely recorded for clinician review.'
                      : args.isInitial
                      ? (args.score >= args.unlockScore
                            ? 'Your detailed clinical modules are now unlocked.'
                            : 'Check-in completed. You can retake this check-in whenever you need.')
                      : 'Thank you for completing the in-depth assessment check-in.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 14,
                    color: AtkPalette.muted,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 28),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AtkPalette.brand,
                      overlayColor: Colors.transparent,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Continue to Dashboard', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
