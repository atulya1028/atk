import 'package:atk/common/theme/atk_palette.dart';
import 'package:atk/common/widgets/atk_portal_art.dart';
import 'package:atk/patient/bloc/intro_cubit.dart';
import 'package:atk/patient/widgets/responsive_action.dart';
import 'package:atk/patient/widgets/responsive_content.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../../common/widgets/novtek_brand_widgets.dart';
import 'package:atk/common/widgets/atk_copyable_icon.dart';

/// Swipeable welcome screens with a centered illustration, text, progress dots,
/// and a next-step button.
class IntroSliderPage extends StatefulWidget {
  const IntroSliderPage({super.key});

  @override
  State<IntroSliderPage> createState() => _IntroSliderPageState();
}

class _IntroSliderPageState extends State<IntroSliderPage> {
  static const _indigo = AtkPalette.brand;
  static const _cyan = AtkPalette.cyan;

  final PageController _controller = PageController();

  static const _slides = <_Slide>[
    _Slide(
      eyebrow: 'CLINICAL RECOVERY COMPANION',
      title: 'Welcome to NovTek ATK',
      text:
          'Your companion on the journey to a healthier, addiction-free life.',
      accent: AtkPalette.brand,
      tint: AtkPalette.brandTint,
      badgeIcon: LucideIcons.sparkles,
    ),
    _Slide(
      eyebrow: 'CONFIDENTIAL ASSESSMENTS',
      illustration: AtkPortalIllustration.assessment,
      title: 'Take Surveys',
      text:
          'Answer simple, confidential surveys to track your progress and get insights.',
      accent: AtkPalette.clinical,
      tint: AtkPalette.clinicalTint,
      badgeIcon: LucideIcons.clipboardCheck,
    ),
    _Slide(
      eyebrow: 'GUIDED CARE & TRIAGE',
      illustration: AtkPortalIllustration.support,
      title: 'Get support when you need it',
      text:
          'Access resources and support to help you stay on track and motivated.',
      accent: AtkPalette.cyan,
      tint: AtkPalette.infoTint,
      badgeIcon: LucideIcons.heartHandshake,
    ),
  ];

  void _finish() {
    Navigator.pushNamed(context, '/login');
  }

  void _next(int page) {
    if (page == _slides.length - 1) {
      _finish();
    } else {
      _showSlide(page + 1);
    }
  }

  void _showSlide(int index) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.jumpToPage(index);
    } else {
      _controller.animateToPage(
        index,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.select((IntroCubit cubit) => cubit);
    return StreamBuilder<int>(
      key: ObjectKey(cubit),
      stream: cubit.stream,
      initialData: cubit.state,
      builder: (context, snapshot) {
        final page = snapshot.requireData;
        final isLast = page == _slides.length - 1;
        return Scaffold(
          backgroundColor: AtkPalette.canvas,
          body: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFEEF3FB), AtkPalette.canvas, Colors.white],
                stops: [0.0, 0.55, 1.0],
              ),
            ),
            child: SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 4),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 760),
                        child: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: NovtekBrandLockup(
                            iconSize: 32,
                            subtitle: 'CLINICAL WELLNESS',
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: PageView.builder(
                      controller: _controller,
                      itemCount: _slides.length,
                      onPageChanged: context.read<IntroCubit>().showPage,
                      itemBuilder: (context, i) => ResponsiveContent(
                        maxWidth: 760,
                        child: _SlideView(slide: _slides[i]),
                      ),
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(_slides.length, (index) {
                      final selected = index == page;
                      return Semantics(
                        button: true,
                        selected: selected,
                        child: Tooltip(
                          message: 'Slide ${index + 1} of ${_slides.length}',
                          child: InkWell(
                            borderRadius: BorderRadius.circular(22),
                            overlayColor: WidgetStateProperty.resolveWith(
                              (states) => states.contains(WidgetState.focused)
                                  ? AtkPalette.brandTint
                                  : Colors.transparent,
                            ),
                            onTap: () => _showSlide(index),
                            child: SizedBox(
                              width: 44,
                              height: 44,
                              child: Center(
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 220),
                                  width: selected ? 32 : 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    gradient: selected
                                        ? const LinearGradient(
                                            colors: [_indigo, _cyan],
                                          )
                                        : null,
                                    color: selected
                                        ? null
                                        : AtkPalette.fieldOutline,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(32, 8, 32, 28),
                    child: ResponsiveContent(
                      maxWidth: 520,
                      child: ResponsiveAction(
                        height: 56,
                        child: FilledButton(
                          onPressed: () => _next(page),
                          style: FilledButton.styleFrom(
                            backgroundColor: _indigo,
                            overlayColor: Colors.transparent,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Flexible(
                                child: Text(
                                  isLast ? 'Get started' : 'Next',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              const AtkCopyableIcon(LucideIcons.arrowRight, size: 18),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SlideView extends StatelessWidget {
  final _Slide slide;
  const _SlideView({required this.slide});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: _buildContent(),
        ),
      ),
    );
  }

  Widget _buildContent() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AtkPalette.surface,
              border: Border.all(color: slide.accent.withValues(alpha: 0.16)),
              boxShadow: AtkPalette.elevatedShadow(slide.accent),
            ),
            child: slide.illustration == null
                ? const NovtekLogoIcon(size: 86)
                : AtkPortalArt(
                    illustration: slide.illustration!,
                    size: 112,
                    backgroundColor: slide.tint,
                  ),
          ),
          const SizedBox(height: 28),
          AtkPillBadge(
            icon: slide.badgeIcon,
            label: slide.eyebrow,
            color: slide.accent,
            backgroundColor: slide.tint,
          ),
          const SizedBox(height: 16),
          Text(
            slide.title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Inter',
              color: AtkPalette.ink,
              fontSize: 28,
              height: 1.2,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.6,
            ),
          ),
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Text(
              slide.text,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Inter',
                color: AtkPalette.muted,
                fontSize: 15.5,
                height: 1.6,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Slide {
  final AtkPortalIllustration? illustration;
  final String eyebrow;
  final String title;
  final String text;
  final Color accent;
  final Color tint;
  final IconData badgeIcon;
  const _Slide({
    this.illustration,
    required this.eyebrow,
    required this.title,
    required this.text,
    required this.accent,
    required this.tint,
    required this.badgeIcon,
  });
}
