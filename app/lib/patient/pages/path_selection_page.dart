import 'dart:async';

import 'package:atk/common/theme/atk_palette.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:atk/patient/models/survey_progress.dart';
import 'package:atk/patient/services/api_client.dart';
import 'package:material_ui/material_ui.dart';
import 'package:atk/common/widgets/back_navigation_button.dart';
import '../../common/widgets/novtek_brand_widgets.dart';

class PathSelectionPage extends StatefulWidget {
  const PathSelectionPage({super.key});

  @override
  State<PathSelectionPage> createState() => _PathSelectionPageState();
}

class _PathSelectionPageState extends State<PathSelectionPage> {
  static const _slate = AtkPalette.ink;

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
      backgroundColor: _slate,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [_slate, Color(0xFF1E293B)],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 760;
              final horizontalPadding = wide ? 32.0 : 24.0;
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
                  24,
                  horizontalPadding,
                  32,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1040),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const BackNavigationButton(
                          fallbackRoute: '/home',
                          onDark: true,
                          labelOnWide: true,
                        ),
                        const SizedBox(height: 12),
                        const NovtekBrandLockup(
                          iconSize: 32,
                          subtitle: 'CLINICAL ASSESSMENT',
                          isDark: true,
                        ),
                        SizedBox(height: wide ? 48 : 32),
                        Text(
                          'Choose your path',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: wide ? 36 : 28,
                            height: 1.15,
                            letterSpacing: -0.5,
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Select the type of clinical check-in you would like to begin.\nWe will guide you through each assessment step.',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            color: Color(0xFF94A3B8),
                            fontSize: 15,
                            height: 1.55,
                          ),
                        ),
                        SizedBox(height: wide ? 32 : 24),
                        if (wide)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: addictionCard),
                              const SizedBox(width: 18),
                              Expanded(child: mentalCard),
                            ],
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
                        const Center(
                          child: Text(
                            'Your answers are strictly confidential and HIPAA/GDPR compliant.',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              color: AtkPalette.muted,
                              fontSize: 12,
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
    required this.title,
    required this.description,
    required this.icon,
    required this.accentColor,
    required this.onTap,
    this.lockedHint,
  });

  const _PathCard.addiction({required VoidCallback onTap})
      : this(
          title: 'Addiction Assessment',
          description: 'Screening for substance dependency & treatment pathways',
          icon: LucideIcons.shieldPlus,
          accentColor: AtkPalette.brand,
          onTap: onTap,
        );

  const _PathCard.mentalHealth({required VoidCallback onTap, String? lockedHint})
      : this(
          title: 'Mental Health Evaluation',
          description: 'Emotional balance, anxiety, stress, and wellbeing telemetry',
          icon: LucideIcons.brain,
          accentColor: const Color(0xFF06B6D4),
          onTap: onTap,
          lockedHint: lockedHint,
        );

  final String title;
  final String description;
  final IconData icon;
  final Color accentColor;
  final VoidCallback onTap;
  final String? lockedHint;

  @override
  Widget build(BuildContext context) {
    final isLocked = lockedHint != null;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      elevation: 4,
      shadowColor: Colors.black.withValues(alpha: 0.12),
      child: NoSplashInkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 140),
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AtkPalette.outline),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      isLocked ? AtkPalette.muted : accentColor,
                      (isLocked ? AtkPalette.muted : accentColor)
                          .withValues(alpha: 0.8),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: (isLocked ? AtkPalette.muted : accentColor)
                          .withValues(alpha: 0.3),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Icon(
                  isLocked ? LucideIcons.lockKeyhole : icon,
                  color: Colors.white,
                  size: 30,
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AtkPalette.ink,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      description,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        color: AtkPalette.muted,
                        height: 1.4,
                      ),
                    ),
                    if (lockedHint != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        lockedHint!,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFB45309),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(
                isLocked
                    ? LucideIcons.lockKeyhole
                    : LucideIcons.chevronRight,
                size: 16,
                color: isLocked ? const Color(0xFFB45309) : const Color(0xFF94A3B8),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
