import 'package:material_ui/material_ui.dart';

import '../widgets/novtek_brand_widgets.dart';

class PortalSignInPage extends StatelessWidget {
  const PortalSignInPage({super.key});

  void _goBack(BuildContext context) {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else {
      navigator.pushReplacementNamed('/intro');
    }
  }

  @override
  Widget build(BuildContext context) {
    const patient = _PortalCard(
      title: 'Patient',
      description: 'Take assessments and track your progress.',
      icon: Icons.person_outline_rounded,
      accent: Color(0xFF0F766E),
      tint: Color(0xFFEBF8F5),
      route: '/patient/login',
    );
    const doctor = _PortalCard(
      title: 'Doctor',
      description: 'Review your patient dashboard and critical cases.',
      icon: Icons.medical_services_outlined,
      accent: Color(0xFF4338CA),
      tint: Color(0xFFEFEEFF),
      route: '/doctor/login',
    );

    return Scaffold(
      backgroundColor: const Color(0xFFF3F6FB),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, viewport) {
            final wide = viewport.maxWidth >= 720;
            final gutter = wide ? 32.0 : 16.0;

            return SingleChildScrollView(
              child: Column(
                children: [
                  Container(
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(
                        bottom: BorderSide(color: Color(0xFFE0E7F0)),
                      ),
                    ),
                    padding: EdgeInsets.symmetric(
                      horizontal: gutter,
                      vertical: 16,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1000),
                        child: Row(
                          children: [
                            const Expanded(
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
                            const SizedBox(width: 8),
                            Tooltip(
                              message: 'Back',
                              child: TextButton.icon(
                                onPressed: () => _goBack(context),
                                style: TextButton.styleFrom(
                                  foregroundColor: const Color(0xFF334155),
                                  minimumSize: const Size(0, 44),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.arrow_back_rounded,
                                  size: 18,
                                ),
                                label: const Text('Back'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      gutter,
                      wide ? 64 : 24,
                      gutter,
                      32,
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
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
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
                    Color(0xFF111B38),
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
    required this.icon,
    required this.accent,
    required this.tint,
    required this.route,
  });

  final String title;
  final String description;
  final IconData icon;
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
    const radius = BorderRadius.all(Radius.circular(20));

    return AnimatedScale(
      duration: duration,
      scale: _pressed && !reduceMotion ? 0.985 : 1,
      child: AnimatedContainer(
        duration: duration,
        decoration: BoxDecoration(
          borderRadius: radius,
          color: active ? widget.tint : Colors.white,
          border: Border.all(
            color: active ? widget.accent : const Color(0xFFDCE5F0),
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
                padding: const EdgeInsets.all(20),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: active ? Colors.white : widget.tint,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(widget.icon, color: widget.accent, size: 24),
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
                                  color: const Color(0xFF111B38),
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            widget.description,
                            style: const TextStyle(color: Color(0xFF475569)),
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
                        Icons.arrow_forward_rounded,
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
