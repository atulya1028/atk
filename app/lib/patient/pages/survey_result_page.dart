import 'package:atk/common/theme/atk_palette.dart';
import 'package:atk/common/widgets/back_navigation_button.dart';
import 'package:atk/common/widgets/lottie_progress_widgets.dart';
import 'package:atk/common/widgets/novtek_brand_widgets.dart';
import 'package:atk/patient/widgets/responsive_content.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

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
  Widget build(BuildContext context) {
    final accent = args.isMental ? AtkPalette.clinical : AtkPalette.brand;
    return Scaffold(
      backgroundColor: AtkPalette.canvas,
      appBar: AppBar(
        leading: const Center(
          child: BackNavigationButton(fallbackRoute: '/home'),
        ),
        title: const Text(
          'Assessment Result',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ResponsiveContent(
            maxWidth: 540,
            child: Container(
              decoration: BoxDecoration(
                color: AtkPalette.surface,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: AtkPalette.outline),
                boxShadow: AtkPalette.elevatedShadow(accent),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(23),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      height: 5,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [accent, AtkPalette.cyan],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const LottieSuccessBadge(size: 88),
                          const SizedBox(height: 18),
                          AtkPillBadge(
                            icon: LucideIcons.circleCheck,
                            label: 'ASSESSMENT RECORDED',
                            color: AtkPalette.success,
                            backgroundColor: AtkPalette.successTint,
                            borderColor: AtkPalette.successBorder,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            args.isMental
                                ? 'Mental Health Evaluation'
                                : 'Clinical Score: ${args.score}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              color: AtkPalette.ink,
                              letterSpacing: -0.4,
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
                              fontFamily: 'Inter',
                              fontSize: 14.5,
                              color: AtkPalette.muted,
                              height: 1.55,
                            ),
                          ),
                          const SizedBox(height: 28),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: accent,
                                overlayColor: Colors.transparent,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 16,
                                ),
                              ),
                              onPressed: () => Navigator.pop(context),
                              child: const Text(
                                'Continue to Dashboard',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
