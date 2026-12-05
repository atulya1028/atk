import 'package:atk/common/widgets/atk_portal_art.dart';
import 'package:atk/common/theme/atk_palette.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:atk/common/widgets/back_navigation_button.dart';

import '../widgets/novtek_brand_widgets.dart';

class PortalSignInPage extends StatelessWidget {
  const PortalSignInPage({super.key});

  @override
  Widget build(BuildContext context) {
    const patient = _PortalCard(
      title: 'Patient',
      description: 'Take assessments and track your progress.',
      illustration: AtkPortalIllustration.patient,
      accent: Color(0xFF0F766E),
      tint: AtkPalette.clinicalTint,
      route: '/patient/login',
    );
    const doctor = _PortalCard(
      title: 'Doctor',
      description: 'Review your patient dashboard and critical cases.',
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
                _buildHeader(gutter),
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
                                children: [patient, SizedBox(height: 12), doctor],
                              ),
                            const SizedBox(height: 12),
                            const Wrap(
                              alignment: WrapAlignment.center,
                              children: [
                                FlaticonCredit(),
                                FlaticonCredit(
                                  artist: FlaticonArtist.roundicons,
                                ),
                              ],
                            ),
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

  Widget _buildHeader(double gutter) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: AtkPalette.outline)),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: gutter, vertical: 16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1000, minHeight: 44),
                child: const Padding(
                  padding: EdgeInsets.only(left: 56),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: NovtekBrandLockup(iconSize: 38, subtitle: 'SIGN IN'),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const Positioned(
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

    return ClipRRect(
      borderRadius: radius,
      child: Stack(
        children: [
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    AtkPalette.ink,
                    Color(0xFF253881),
                    Color(0xFF225964),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            right: wide ? -15 : -158,
            top: -160,
            child: ExcludeSemantics(
              child: Container(
                width: 370,
                height: 370,
                padding: const EdgeInsets.all(33),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white24),
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white24),
                    color: Colors.white.withValues(alpha: 0.04),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: wide ? 42 : 22,
              vertical: wide ? 56 : 30,
            ),
            child: SizedBox(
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
          ),
        ],
      ),
    );
  }
}

class _PortalCard extends StatefulWidget {
  const _PortalCard({
    required this.title,
    required this.description,
    required this.illustration,
    required this.accent,
    required this.tint,
    required this.route,
  });

  final String title;
  final String description;
  final AtkPortalIllustration illustration;
  final Color accent;
  final Color tint;
  final String route;

  @override
  State<_PortalCard> createState() => _PortalCardState();
}

class _PortalCardState extends State<_PortalCard> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final active = _hovered || _focused || _pressed;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 160);
    const radius = BorderRadius.all(Radius.circular(22));

    return AnimatedScale(
      duration: duration,
      scale: _pressed && !reduceMotion ? 0.985 : 1,
      child: AnimatedContainer(
        duration: duration,
        decoration: BoxDecoration(
          borderRadius: radius,
          color: active ? widget.tint : Colors.white,
          border: Border.all(
            color: active ? widget.accent : AtkPalette.outline,
            width: 2,
          ),
          boxShadow: [
            BoxShadow(
              color: widget.accent.withValues(alpha: active ? 0.14 : 0.06),
              blurRadius: active ? 22 : 12,
              offset: const Offset(0, 7),
            ),
          ],
        ),
        child: Semantics(
          button: true,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: radius,
              onTap: () => Navigator.of(context).pushNamed(widget.route),
              onHover: (hovered) => setState(() => _hovered = hovered),
              onFocusChange: (focused) => setState(() => _focused = focused),
              onHighlightChanged: (pressed) =>
                  setState(() => _pressed = pressed),
              mouseCursor: SystemMouseCursors.click,
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AtkPortalArt(
                      illustration: widget.illustration,
                      size: 50,
                      backgroundColor: active ? AtkPalette.surface : widget.tint,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.title,
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  color: AtkPalette.ink,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            widget.description,
                            style: const TextStyle(color: AtkPalette.muted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    AnimatedContainer(
                      duration: duration,
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: active ? widget.accent : widget.tint,
                      ),
                      child: Icon(
                        LucideIcons.arrowRight,
                        size: 17,
                        color: active ? Colors.white : widget.accent,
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
