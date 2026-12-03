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
    final delegates = color == null
        ? null
        : LottieDelegates(
            values: [
              ValueDelegate.strokeColor(const ['Ring', '**'], value: color!),
              ValueDelegate.color(const ['Pulse', '**'], value: color!),
            ],
          );

    final widget = SizedBox.square(
      dimension: size,
      child: Lottie.asset(
        'assets/lottie/loading_spinner.json',
        width: size,
        height: size,
        fit: BoxFit.contain,
        repeat: true,
        delegates: delegates,
        errorBuilder: (_, _, _) => CircularProgressIndicator(
          strokeWidth: size < 32 ? 2.2 : 3.0,
          color: color,
        ),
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

enum _SignOutPhase { prompt, signingOut, completed }

/// Shared sign-out confirmation dialog with an animated Lottie progress bar
/// that clearly fills to 100% before completing sign-out across all portals.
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
      ValueNotifier(_SignOutPhase.prompt);

  @override
  void dispose() {
    _phase.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (_phase.value != _SignOutPhase.prompt) return;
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
        final isBusy = phase != _SignOutPhase.prompt;
        final progress = switch (phase) {
          _SignOutPhase.prompt => 0.0,
          _SignOutPhase.signingOut => 0.78,
          _SignOutPhase.completed => 1.0,
        };
        final barColor = phase == _SignOutPhase.completed
            ? const Color(0xFF059669)
            : widget.accentColor;

        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text(
            widget.title,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.message),
              const SizedBox(height: 14),
              LottieLinearProgressBar(
                value: progress,
                color: barColor,
                backgroundColor: barColor.withValues(alpha: 0.14),
                height: 8,
              ),
              if (phase == _SignOutPhase.signingOut) ...[
                const SizedBox(height: 8),
                Text(
                  'Signing out securely…',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: widget.accentColor,
                  ),
                ),
              ] else if (phase == _SignOutPhase.completed) ...[
                const SizedBox(height: 8),
                const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.check_circle_rounded,
                      size: 16,
                      color: Color(0xFF059669),
                    ),
                    SizedBox(width: 6),
                    Text(
                      'Logged out successfully • 100%',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF059669),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: isBusy ? null : () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: isBusy ? null : _confirm,
              style: FilledButton.styleFrom(backgroundColor: barColor),
              child: Text(
                switch (phase) {
                  _SignOutPhase.prompt => 'Sign out',
                  _SignOutPhase.signingOut => 'Signing out…',
                  _SignOutPhase.completed => 'Signed out',
                },
              ),
            ),
          ],
        );
      },
    );
  }
}
