import 'dart:async';

import 'package:atk/common/theme/atk_palette.dart';
import 'package:atk/common/widgets/back_navigation_button.dart';
import 'package:atk/patient/models/survey_progress.dart';
import 'package:atk/patient/services/api_client.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../../common/widgets/novtek_brand_widgets.dart';
import 'package:atk/common/widgets/atk_copyable_icon.dart';

class PathSelectionPage extends StatefulWidget {
  const PathSelectionPage({super.key});

  @override
  State<PathSelectionPage> createState() => _PathSelectionPageState();
}

class _PathSelectionPageState extends State<PathSelectionPage> {
  final _updates = StreamController<SurveyProgressSummary>.broadcast();
  SurveyProgressSummary _progress = const SurveyProgressSummary();

  @override
  void initState() {
    super.initState();
    _loadProgress();
  }

  Future<void> _loadProgress() async {
    try {
      final status = await ApiClient.surveyStatus();
      if (!mounted) return;
      _progress = SurveyProgressSummary.fromStatusJson(status);
      _updates.add(_progress);
    } on ApiException {
      // Keeps locked default until Initial status is confirmed.
    } catch (_) {}
  }

  @override
  void dispose() {
    _updates.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<SurveyProgressSummary>(
      stream: _updates.stream,
      initialData: _progress,
      builder: (context, snapshot) => _buildPage(context, snapshot.requireData),
    );
  }

  Widget _buildPage(BuildContext context, SurveyProgressSummary progress) {
    return Scaffold(
      backgroundColor: AtkPalette.ink,
      body: Container(
        decoration: const BoxDecoration(gradient: AtkPalette.heroGradient),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 760;
              final horizontalPadding = wide ? 36.0 : 20.0;
              final mentalLocked = !progress.mentalUnlocked;
              final addictionCard = _PathCard.addiction(
                onTap: () => Navigator.pushNamedAndRemoveUntil(
                  context,
                  '/addiction',
                  (_) => false,
                ),
              );
              final mentalCard = _PathCard.mentalHealth(
                lockedHint: mentalLocked
                    ? 'Locked • Score ${progress.unlockScore}+ in Initial Assessment required'
                    : null,
                onTap: () => Navigator.pushNamedAndRemoveUntil(
                  context,
                  '/mental_health',
                  (_) => false,
                ),
              );
              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  20,
                  horizontalPadding,
                  32,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1020),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const BackNavigationButton(
                              fallbackRoute: '/home',
                              onDark: true,
                            ),
                            const SizedBox(width: 14),
                            const Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: NovtekBrandLockup(
                                  iconSize: 32,
                                  subtitle: 'CLINICAL ASSESSMENT',
                                  isDark: true,
                                ),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: wide ? 44 : 28),
                        const AtkPillBadge(
                          icon: LucideIcons.compass,
                          label: 'GUIDED CLINICAL CARE',
                          onDark: true,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Choose your path',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: wide ? 36 : 28,
                            height: 1.15,
                            letterSpacing: -0.7,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Select the type of clinical check-in you would like to begin.\nWe will guide you through each assessment step.',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            color: Colors.white.withValues(alpha: 0.78),
                            fontSize: 15,
                            height: 1.55,
                          ),
                        ),
                        SizedBox(height: wide ? 32 : 24),
                        if (wide)
                          IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(child: addictionCard),
                                const SizedBox(width: 20),
                                Expanded(child: mentalCard),
                              ],
                            ),
                          )
                        else
                          Column(
                            children: [
                              addictionCard,
                              const SizedBox(height: 14),
                              mentalCard,
                            ],
                          ),
                        const SizedBox(height: 28),
                        Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.14),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AtkCopyableIcon(
                                  LucideIcons.shieldCheck,
                                  size: 14,
                                  color: Colors.white.withValues(alpha: 0.8),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    'Your answers are strictly confidential and HIPAA/GDPR compliant.',
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      color: Colors.white.withValues(
                                        alpha: 0.78,
                                      ),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _PathCard extends StatelessWidget {
  const _PathCard({
    required this.badge,
    required this.title,
    required this.description,
    required this.cta,
    required this.icon,
    required this.accentColor,
    required this.onTap,
    this.lockedHint,
  });

  const _PathCard.addiction({required VoidCallback onTap})
    : this(
        badge: 'STAGE 1 & 3',
        title: 'Addiction Assessment',
        description:
            'Screening for substance dependency & treatment pathways',
        cta: 'Open Addiction Track',
        icon: LucideIcons.shieldPlus,
        accentColor: AtkPalette.brand,
        onTap: onTap,
      );

  const _PathCard.mentalHealth({required VoidCallback onTap, String? lockedHint})
    : this(
        badge: 'STAGE 2 EVALUATION',
        title: 'Mental Health Evaluation',
        description:
            'Emotional balance, anxiety, stress, and wellbeing telemetry',
        cta: 'Open Mental Health Track',
        icon: LucideIcons.brain,
        accentColor: AtkPalette.cyan,
        onTap: onTap,
        lockedHint: lockedHint,
      );

  final String badge;
  final String title;
  final String description;
  final String cta;
  final IconData icon;
  final Color accentColor;
  final VoidCallback onTap;
  final String? lockedHint;

  @override
  Widget build(BuildContext context) {
    final isLocked = lockedHint != null;
    final activeAccent = isLocked ? AtkPalette.muted : accentColor;
    return Material(
      color: AtkPalette.surface,
      borderRadius: BorderRadius.circular(22),
      elevation: 0,
      child: NoSplashInkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: AtkPalette.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: isLocked
                  ? AtkPalette.outline
                  : accentColor.withValues(alpha: 0.28),
            ),
            boxShadow: AtkPalette.elevatedShadow(activeAccent),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(21),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  height: 4,
                  color: activeAccent,
                ),
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  activeAccent,
                                  activeAccent.withValues(alpha: 0.8),
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(
                                  color: activeAccent.withValues(alpha: 0.28),
                                  blurRadius: 12,
                                  offset: const Offset(0, 5),
                                ),
                              ],
                            ),
                            child: AtkCopyableIcon(
                              isLocked ? LucideIcons.lockKeyhole : icon,
                              color: Colors.white,
                              size: 28,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  badge,
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.8,
                                    color: activeAccent,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  title,
                                  style: const TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 18.5,
                                    fontWeight: FontWeight.w800,
                                    color: AtkPalette.ink,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  description,
                                  style: const TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 13.5,
                                    color: AtkPalette.muted,
                                    height: 1.45,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (lockedHint != null) ...[
                        const SizedBox(height: 14),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: AtkPalette.warningTint,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AtkPalette.warningBorder),
                          ),
                          child: Text(
                            lockedHint!,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFB45309),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: activeAccent.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                cta,
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: activeAccent,
                                ),
                              ),
                            ),
                            AtkCopyableIcon(
                              LucideIcons.arrowRight,
                              size: 16,
                              color: activeAccent,
                            ),
                          ],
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
    );
  }
}
