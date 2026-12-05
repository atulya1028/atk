import 'package:atk/common/theme/atk_palette.dart';
import 'package:atk/common/widgets/atk_portal_art.dart';
import 'package:atk/common/widgets/back_navigation_button.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/novtek_brand_widgets.dart';

class PortalSignInPage extends StatelessWidget {
  const PortalSignInPage({super.key});

  @override
  Widget build(BuildContext context) {
    const patient = _PortalCard(
      badge: 'PATIENT CARE',
      title: 'Patient',
      description: 'Take assessments and track your progress.',
      ctaLabel: 'Continue to Patient Portal',
      illustration: AtkPortalIllustration.patient,
      accent: AtkPalette.clinical,
      tint: AtkPalette.clinicalTint,
      route: '/patient/login',
    );
    const doctor = _PortalCard(
      badge: 'CLINICAL WORKSPACE',
      title: 'Doctor',
      description: 'Review your patient dashboard and critical cases.',
      ctaLabel: 'Continue to Doctor Portal',
      illustration: AtkPortalIllustration.doctor,
      accent: AtkPalette.brand,
      tint: AtkPalette.brandTint,
      route: '/doctor/login',
    );

    return Scaffold(
      backgroundColor: AtkPalette.canvas,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, viewport) {
            final wide = viewport.maxWidth >= 720;
            final gutter = wide ? 32.0 : 16.0;

            return Column(
              children: [
                _buildHeader(gutter, wide),
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.symmetric(
                        horizontal: gutter,
                        vertical: wide ? 32 : 20,
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1000),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _PortalHeading(wide: wide),
                            SizedBox(height: wide ? 24 : 16),
                            if (wide)
                              const IntrinsicHeight(
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Expanded(child: patient),
                                    SizedBox(width: 20),
                                    Expanded(child: doctor),
                                  ],
                                ),
                              )
                            else
                              const Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [patient, SizedBox(height: 14), doctor],
                              ),
                            const SizedBox(height: 20),
                            const _SecurityFooter(),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildHeader(double gutter, bool wide) {
    return Container(
      decoration: BoxDecoration(
        color: AtkPalette.surface,
        border: const Border(bottom: BorderSide(color: AtkPalette.outline)),
        boxShadow: [
          BoxShadow(
            color: AtkPalette.ink.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: gutter, vertical: 16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1000, minHeight: 44),
                child: Padding(
                  padding: const EdgeInsets.only(left: 56),
                  child: Row(
                    children: [
                      const Flexible(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: NovtekBrandLockup(
                              iconSize: 38,
                              subtitle: 'SIGN IN',
                            ),
                          ),
                        ),
                      ),
                      if (wide) ...[
                        const SizedBox(width: 12),
                        const AtkPillBadge(
                          icon: LucideIcons.shieldCheck,
                          label: 'Role-Isolated Access',
                          color: AtkPalette.clinical,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          const Positioned(
            top: 20,
            left: 20,
            child: BackNavigationButton(fallbackRoute: '/intro'),
          ),
        ],
      ),
    );
  }
}

class _PortalHeading extends StatelessWidget {
  const _PortalHeading({required this.wide});

  final bool wide;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(24));
    final titleStyle = wide
        ? Theme.of(context).textTheme.displaySmall
        : Theme.of(context).textTheme.headlineMedium;

    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: AtkPalette.elevatedShadow(AtkPalette.ink),
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          children: [
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(gradient: AtkPalette.heroGradient),
              ),
            ),
            Positioned(
              right: wide ? -20 : -150,
              top: -155,
              child: ExcludeSemantics(
                child: Container(
                  width: 360,
                  height: 360,
                  padding: const EdgeInsets.all(34),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.14),
                    ),
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.16),
                      ),
                      color: Colors.white.withValues(alpha: 0.04),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: -80,
              bottom: -120,
              child: ExcludeSemantics(
                child: Container(
                  width: 240,
                  height: 240,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AtkPalette.cyan.withValues(alpha: 0.12),
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: wide ? 40 : 24,
                vertical: wide ? 44 : 28,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const AtkPillBadge(
                    icon: LucideIcons.sparkles,
                    label: 'NOVTEK ATK CLINICAL PLATFORM',
                    onDark: true,
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: Text(
                      'Choose your portal',
                      style: titleStyle?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.8,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Select your dedicated workspace for confidential assessments or real-time clinical triage.',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      color: Colors.white.withValues(alpha: 0.78),
                      fontSize: wide ? 15.5 : 14,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SecurityFooter extends StatelessWidget {
  const _SecurityFooter();

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 18,
      runSpacing: 8,
      children: const [
        _TrustItem(
          icon: LucideIcons.lockKeyhole,
          label: 'Encrypted Sessions',
        ),
        _TrustItem(
          icon: LucideIcons.shieldCheck,
          label: 'HIPAA / GDPR Ready',
        ),
        _TrustItem(
          icon: LucideIcons.activity,
          label: 'Real-Time Clinical Sync',
        ),
      ],
    );
  }
}

class _TrustItem extends StatelessWidget {
  const _TrustItem({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13.5, color: AtkPalette.muted),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AtkPalette.muted,
            ),
          ),
        ),
      ],
    );
  }
}

typedef _CardInteraction = ({bool hovered, bool focused, bool pressed});

class _PortalCard extends StatefulWidget {
  const _PortalCard({
    required this.badge,
    required this.title,
    required this.description,
    required this.ctaLabel,
    required this.illustration,
    required this.accent,
    required this.tint,
    required this.route,
  });

  final String badge;
  final String title;
  final String description;
  final String ctaLabel;
  final AtkPortalIllustration illustration;
  final Color accent;
  final Color tint;
  final String route;

  @override
  State<_PortalCard> createState() => _PortalCardState();
}

class _PortalCardState extends State<_PortalCard> {
  final ValueNotifier<_CardInteraction> _interaction = ValueNotifier((
    hovered: false,
    focused: false,
    pressed: false,
  ));

  @override
  void dispose() {
    _interaction.dispose();
    super.dispose();
  }

  void _update({bool? hovered, bool? focused, bool? pressed}) {
    final current = _interaction.value;
    _interaction.value = (
      hovered: hovered ?? current.hovered,
      focused: focused ?? current.focused,
      pressed: pressed ?? current.pressed,
    );
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 160);
    const radius = BorderRadius.all(Radius.circular(22));

    return ValueListenableBuilder<_CardInteraction>(
      valueListenable: _interaction,
      builder: (context, state, _) {
        final active = state.hovered || state.focused || state.pressed;
        return AnimatedScale(
          duration: duration,
          scale: state.pressed && !reduceMotion ? 0.988 : 1,
          child: AnimatedContainer(
            duration: duration,
            decoration: BoxDecoration(
              borderRadius: radius,
              color: active ? widget.tint : AtkPalette.surface,
              border: Border.all(
                color: active ? widget.accent : AtkPalette.outline,
                width: active ? 2 : 1.2,
              ),
              boxShadow: active
                  ? AtkPalette.elevatedShadow(widget.accent)
                  : AtkPalette.cardShadow(AtkPalette.ink),
            ),
            child: Semantics(
              button: true,
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  borderRadius: radius,
                  overlayColor: const WidgetStatePropertyAll<Color?>(
                    Colors.transparent,
                  ),
                  splashFactory: NoSplash.splashFactory,
                  onTap: () => Navigator.of(context).pushNamed(widget.route),
                  onHover: (hovered) => _update(hovered: hovered),
                  onFocusChange: (focused) => _update(focused: focused),
                  onHighlightChanged: (pressed) => _update(pressed: pressed),
                  mouseCursor: SystemMouseCursors.click,
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AtkPortalArt(
                              illustration: widget.illustration,
                              size: 56,
                              backgroundColor: active
                                  ? AtkPalette.surface
                                  : widget.tint,
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    widget.badge,
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.9,
                                      color: widget.accent,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    widget.title,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleLarge
                                        ?.copyWith(
                                          color: AtkPalette.ink,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 21,
                                        ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    widget.description,
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      color: AtkPalette.muted,
                                      fontSize: 14,
                                      height: 1.45,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: active
                                ? widget.accent
                                : AtkPalette.canvasWarm,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: active
                                  ? widget.accent
                                  : AtkPalette.outline,
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  widget.ctaLabel,
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: active
                                        ? Colors.white
                                        : AtkPalette.ink,
                                  ),
                                ),
                              ),
                              Icon(
                                LucideIcons.arrowRight,
                                size: 17,
                                color: active ? Colors.white : widget.accent,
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
      },
    );
  }
}
