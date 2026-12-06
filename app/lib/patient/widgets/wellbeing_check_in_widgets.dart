import 'package:atk/common/theme/atk_palette.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:atk/common/widgets/lottie_progress_widgets.dart';
import 'package:atk/common/widgets/novtek_brand_widgets.dart';
import 'package:atk/patient/bloc/wellbeing_cubit.dart';
import 'package:atk/patient/widgets/responsive_action.dart';
import 'package:atk/patient/widgets/responsive_content.dart';
import 'package:atk/patient/widgets/submit_wellbeing_check_in.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:atk/common/widgets/back_navigation_button.dart';
import 'package:atk/common/widgets/atk_copyable_icon.dart';

/// Selectable radio-style card used across wellbeing check-in screens.
class WellbeingOptionTile extends StatelessWidget {
  const WellbeingOptionTile({
    super.key,
    required this.title,
    required this.selected,
    required this.onTap,
    this.accentColor = AtkPalette.clinical,
  });

  final String title;
  final bool selected;
  final VoidCallback onTap;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? const Color(0xFFE5F3F2) : Colors.white,
      borderRadius: BorderRadius.circular(15),
      child: NoSplashInkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          // Constant 1.5px border and w600 weight keep rows from shifting on tap.
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: selected ? accentColor : const Color(0xFFE1E8E8),
              width: 1.5,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF263D3F),
                  ),
                ),
              ),
              AtkCopyableIcon(
                selected ? LucideIcons.circleDot : LucideIcons.circle,
                color: selected ? accentColor : Colors.grey,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Configuration for a two-question wellbeing check-in screen.
class WellbeingQuestionSection {
  const WellbeingQuestionSection({
    required this.responseKey,
    required this.prompt,
    required this.options,
  });

  final String responseKey;
  final String prompt;
  final List<String> options;
}

/// Shared layout and submission flow for wellbeing check-in pages.
class WellbeingCheckInScaffold extends StatelessWidget {
  const WellbeingCheckInScaffold({
    super.key,
    required this.topic,
    required this.appBarTitle,
    required this.stepLabel,
    required this.progress,
    required this.heading,
    required this.subheading,
    required this.firstQuestion,
    required this.secondQuestion,
    required this.disclaimerIcon,
    required this.disclaimerText,
  });

  static const Color teal = AtkPalette.clinical;

  final String topic;
  final String appBarTitle;
  final String stepLabel;
  final double progress;
  final String heading;
  final String subheading;
  final WellbeingQuestionSection firstQuestion;
  final WellbeingQuestionSection secondQuestion;
  final IconData disclaimerIcon;
  final String disclaimerText;

  @override
  Widget build(BuildContext context) {
    final cubit = context.select((WellbeingCubit cubit) => cubit);
    return StreamBuilder<WellbeingState>(
      key: ObjectKey(cubit),
      stream: cubit.stream,
      initialData: cubit.state,
      builder: (context, snapshot) {
        final state = snapshot.requireData;
        final responses = state.responses;
        final firstValue = responses[firstQuestion.responseKey];
        final secondValue = responses[secondQuestion.responseKey];
        return Scaffold(
          backgroundColor: AtkPalette.canvas,
          appBar: AppBar(
            leading: const Center(
              child: BackNavigationButton(fallbackRoute: '/home'),
            ),
            backgroundColor: AtkPalette.canvas,
            elevation: 0,
            foregroundColor: AtkPalette.clinicalInk,
            title: Text(
              appBarTitle,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ResponsiveContent(
                maxWidth: 760,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Expanded(
                          child: Text(
                            'YOUR WELLNESS JOURNEY',
                            style: TextStyle(
                              fontSize: 11,
                              letterSpacing: 1.2,
                              fontWeight: FontWeight.w700,
                              color: teal,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        LottieProgressRing(
                          progress: progress,
                          size: 20,
                          color: teal,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          stepLabel,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: teal,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    LottieLinearProgressBar(
                      value: progress,
                      height: 7,
                      color: teal,
                      backgroundColor: const Color(0xFFE0EAEA),
                    ),
                    const SizedBox(height: 28),
                    Text(
                      heading,
                      style: const TextStyle(
                        fontSize: 27,
                        height: 1.25,
                        fontWeight: FontWeight.w700,
                        color: AtkPalette.clinicalInk,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      subheading,
                      style: const TextStyle(
                        fontSize: 14,
                        height: 1.6,
                        color: Color(0xFF718080),
                      ),
                    ),
                    const SizedBox(height: 30),
                    ..._buildQuestionSection(
                      context,
                      firstQuestion,
                      firstValue,
                    ),
                    const SizedBox(height: 24),
                    ..._buildQuestionSection(
                      context,
                      secondQuestion,
                      secondValue,
                    ),
                    const SizedBox(height: 20),
                    Container(
                      padding: const EdgeInsets.all(15),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEAF3F2),
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AtkCopyableIcon(disclaimerIcon, color: teal),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              disclaimerText,
                              style: const TextStyle(
                                fontSize: 12,
                                height: 1.5,
                                color: Color(0xFF526C6D),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 28),
                    ResponsiveAction(
                      height: 54,
                      child: ElevatedButton(
                        onPressed:
                            !state.saving &&
                                firstValue != null &&
                                secondValue != null
                            ? () => submitWellbeingCheckIn(context, topic)
                            : null,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: teal,
                          overlayColor: Colors.transparent,
                          disabledBackgroundColor: const Color(0xFFB8CDCE),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(15),
                          ),
                        ),
                        child: state.saving
                            ? const LottieLoadingIndicator(
                                size: 22,
                                color: teal,
                                semanticsLabel: 'Saving check-in',
                              )
                            : const Text(
                                'Continue',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  List<Widget> _buildQuestionSection(
    BuildContext context,
    WellbeingQuestionSection section,
    String? selectedValue,
  ) {
    return [
      Text(
        section.prompt,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: Color(0xFF263D3F),
        ),
      ),
      const SizedBox(height: 14),
      ...section.options.map(
        (option) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: WellbeingOptionTile(
            title: option,
            selected: selectedValue == option,
            accentColor: teal,
            onTap: () => context.read<WellbeingCubit>().select(
              section.responseKey,
              option,
            ),
          ),
        ),
      ),
    ];
  }
}
