import 'package:material_ui/material_ui.dart';

import '../widgets/novtek_brand_widgets.dart';

class PortalSignInPage extends StatelessWidget {
  const PortalSignInPage({super.key});

  @override
  Widget build(BuildContext context) {
    const patient = _PortalCard(
      title: 'Patient',
      description: 'Take assessments and track your progress.',
      icon: Icons.favorite_outline_rounded,
      accent: Color(0xFF0F766E),
      tint: Color(0xFFECFDF5),
      route: '/patient/login',
    );
    const doctor = _PortalCard(
      title: 'Doctor',
      description: 'Review your patient dashboard and critical cases.',
      icon: Icons.medical_services_outlined,
      accent: Color(0xFF4338CA),
      tint: Color(0xFFEEF2FF),
      route: '/doctor/login',
    );

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FC),
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFEFF2FF), Color(0xFFF8FAFC), Color(0xFFE5F6F3)],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, viewport) => SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: viewport.maxHeight),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              BackButton(
                                onPressed: () {
                                  final navigator = Navigator.of(context);
                                  if (navigator.canPop()) {
                                    navigator.pop();
                                  } else {
                                    navigator.pushReplacementNamed('/intro');
                                  }
                                },
                              ),
                              const SizedBox(width: 8),
                              const Expanded(
                                child: NovtekBrandLockup(subtitle: 'SIGN IN'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 28),
                          Text(
                            'Choose your portal',
                            style: Theme.of(context).textTheme.headlineMedium
                                ?.copyWith(
                                  color: const Color(0xFF0F172A),
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                          const SizedBox(height: 20),
                          if (viewport.maxWidth >= 680)
                            const Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: patient),
                                SizedBox(width: 16),
                                Expanded(child: doctor),
                              ],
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
                ),
              ),
            ),
          ),
        ),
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

  @override
  Widget build(BuildContext context) {
    final active = _hovered || _focused;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180);
    const radius = BorderRadius.all(Radius.circular(22));

    return AnimatedContainer(
      duration: duration,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: widget.accent.withValues(alpha: active ? 0.20 : 0.10),
            blurRadius: active ? 24 : 14,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: () => Navigator.of(context).pushNamed(widget.route),
          onHover: (hovered) => setState(() => _hovered = hovered),
          onFocusChange: (focused) => setState(() => _focused = focused),
          mouseCursor: SystemMouseCursors.click,
          child: AnimatedContainer(
            duration: duration,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              borderRadius: radius,
              color: active ? widget.tint : Colors.white,
              border: Border.all(
                color: active ? widget.accent : const Color(0xFFDFE7F0),
                width: 2,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: widget.tint,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(widget.icon, color: widget.accent),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: const Color(0xFF0F172A),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        widget.description,
                        style: const TextStyle(color: Color(0xFF475569)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                AnimatedSlide(
                  duration: duration,
                  offset: active ? const Offset(0.18, 0) : Offset.zero,
                  child: Icon(Icons.arrow_forward_rounded, color: widget.accent),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
