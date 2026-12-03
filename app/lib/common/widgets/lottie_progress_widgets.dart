import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';

/// Animated Lottie clinical spinner for inline actions and page loading states.
class LottieLoadingIndicator extends StatelessWidget {
  const LottieLoadingIndicator({
    super.key,
    this.size = 24,
    this.color,
    this.semanticsLabel,
  });

  final double size;
  final Color? color;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final widget = SizedBox.square(
      dimension: size,
      child: CircularProgressIndicator(
        strokeWidth: size < 32 ? 2.2 : 2.8,
        color: color,
      ),
    );

    if (semanticsLabel == null) return widget;
    return Semantics(label: semanticsLabel, child: widget);
  }
}

/// Centered Lottie spinner with a status label for full-page or section loading.
class LottieLoadingView extends StatelessWidget {
  const LottieLoadingView({
    super.key,
    required this.message,
    this.color,
    this.size = 84,
  });

  final String message;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LottieLoadingIndicator(
              size: size,
              color: color,
              semanticsLabel: message,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Colors.grey.shade600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Determinate radial Lottie progress ring that smoothly animates toward [progress].
class LottieProgressRing extends StatelessWidget {
  const LottieProgressRing({
    super.key,
    required this.progress,
    this.size = 26,
    this.color,
  });

  final double progress;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final target = progress.clamp(0.0, 1.0);
    final delegates = color == null
        ? null
        : LottieDelegates(
            values: [
              ValueDelegate.strokeColor(const ['Progress', '**'], value: color!),
            ],
          );

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: target),
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
      builder: (_, value, _) => SizedBox.square(
        dimension: size,
        child: Lottie.asset(
          'assets/lottie/progress_ring.json',
          width: size,
          height: size,
          fit: BoxFit.contain,
          controller: AlwaysStoppedAnimation<double>(value),
          delegates: delegates,
          errorBuilder: (_, _, _) => CircularProgressIndicator(
            value: value,
            strokeWidth: 3,
            color: color,
          ),
        ),
      ),
    );
  }
}

/// Determinate horizontal Lottie progress bar smoothly animated toward [value].
class LottieLinearProgressBar extends StatelessWidget {
  const LottieLinearProgressBar({
    super.key,
    required this.value,
    this.color = const Color(0xFF197278),
    this.backgroundColor = const Color(0xFFE0EAEA),
    this.height = 8,
    this.borderRadius = 999,
  });

  final double value;
  final Color color;
  final Color backgroundColor;
  final double height;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final target = value.clamp(0.0, 1.0);
    final delegates = LottieDelegates(
      values: [
        ValueDelegate.strokeColor(const ['Bar', '**'], value: color),
        ValueDelegate.color(const ['Track', '**'], value: backgroundColor),
      ],
    );

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: target),
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
      builder: (_, animatedValue, _) => ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: SizedBox(
          width: double.infinity,
          height: height,
          child: Lottie.asset(
            'assets/lottie/progress_bar.json',
            fit: BoxFit.fill,
            controller: AlwaysStoppedAnimation<double>(animatedValue),
            delegates: delegates,
            errorBuilder: (_, _, _) => LinearProgressIndicator(
              value: animatedValue,
              minHeight: height,
              backgroundColor: backgroundColor,
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ),
      ),
    );
  }
}

/// Non-looping Lottie completion badge rendered on result and confirmation views.
class LottieSuccessBadge extends StatelessWidget {
  const LottieSuccessBadge({
    super.key,
    this.size = 88,
    this.color,
  });

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final delegates = color == null
        ? null
        : LottieDelegates(
            values: [
              ValueDelegate.color(const ['Badge', '**'], value: color!),
            ],
          );

    return SizedBox.square(
      dimension: size,
      child: Lottie.asset(
        'assets/lottie/success_check.json',
        width: size,
        height: size,
        fit: BoxFit.contain,
        repeat: false,
        delegates: delegates,
        errorBuilder: (_, _, _) => CircleAvatar(
          radius: size / 2,
          backgroundColor: color ?? const Color(0xFF4F46E5),
          child: Icon(
            Icons.check_rounded,
            color: Colors.white,
            size: size * 0.48,
          ),
        ),
      ),
    );
  }
}

enum _SignOutPhase { starting, signingOut, completed }

/// Immediately signs out while displaying a compact Lottie progress bar dialog
/// without a confirmation alert step across Patient, Doctor, and Admin portals.
Future<bool> showLottieSignOutDialog({
  required BuildContext context,
  required String title,
  required String message,
  required Color accentColor,
  required Future<void> Function() onConfirmSignOut,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _LottieSignOutDialog(
      title: title,
      message: message,
      accentColor: accentColor,
      onConfirmSignOut: onConfirmSignOut,
    ),
  );
  return result == true;
}

class _LottieSignOutDialog extends StatefulWidget {
  const _LottieSignOutDialog({
    required this.title,
    required this.message,
    required this.accentColor,
    required this.onConfirmSignOut,
  });

  final String title;
  final String message;
  final Color accentColor;
  final Future<void> Function() onConfirmSignOut;

  @override
  State<_LottieSignOutDialog> createState() => _LottieSignOutDialogState();
}

class _LottieSignOutDialogState extends State<_LottieSignOutDialog> {
  final ValueNotifier<_SignOutPhase> _phase =
      ValueNotifier(_SignOutPhase.starting);
  bool _started = false;

  @override
  void initState() {
    super.initState();
    // Kick off sign-out immediately after the initial 0% bar frame so the
    // Lottie progress bar animates smoothly from 0% -> 78% -> 100%.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _runSignOut();
    });
  }

  @override
  void dispose() {
    _phase.dispose();
    super.dispose();
  }

  Future<void> _runSignOut() async {
    if (_started || !mounted) return;
    _started = true;
    _phase.value = _SignOutPhase.signingOut;
    try {
      await Future.wait([
        widget.onConfirmSignOut(),
        Future<void>.delayed(const Duration(milliseconds: 450)),
      ]);
      if (!mounted) return;
      _phase.value = _SignOutPhase.completed;
      await Future<void>.delayed(const Duration(milliseconds: 450));
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) Navigator.of(context).pop(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<_SignOutPhase>(
      valueListenable: _phase,
      builder: (context, phase, _) {
        final progress = switch (phase) {
          _SignOutPhase.starting => 0.0,
          _SignOutPhase.signingOut => 0.78,
          _SignOutPhase.completed => 1.0,
        };
        final barColor = phase == _SignOutPhase.completed
            ? const Color(0xFF059669)
            : widget.accentColor;

        return Dialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    phase == _SignOutPhase.completed
                        ? 'Signed out'
                        : 'Signing out…',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 12),
                  LottieLinearProgressBar(
                    value: progress,
                    color: barColor,
                    backgroundColor: barColor.withValues(alpha: 0.14),
                    height: 8,
                  ),
                  const SizedBox(height: 10),
                  if (phase == _SignOutPhase.completed)
                    const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.check_circle_rounded,
                          size: 16,
                          color: Color(0xFF059669),
                        ),
                        SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Logged out successfully • 100%',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF059669),
                            ),
                          ),
                        ),
                      ],
                    )
                  else
                    Text(
                      'Signing out securely…',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: widget.accentColor,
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
