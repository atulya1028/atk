import 'dart:async';

import 'package:atk/common/theme/atk_palette.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';
import 'package:atk/common/widgets/atk_copyable_icon.dart';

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
    final foreground = color ?? Theme.of(context).colorScheme.primary;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Semantics(
      label: semanticsLabel ?? 'Loading',
      liveRegion: true,
      child: SizedBox.square(
        dimension: size,
        child: Lottie.asset(
          'assets/lottie/loading_spinner.json',
          fit: BoxFit.contain,
          controller: reduceMotion
              ? const AlwaysStoppedAnimation<double>(0.35)
              : null,
          repeat: !reduceMotion,
          delegates: LottieDelegates(
            values: [
              ValueDelegate.strokeColor(const ['Ring', '**'], value: foreground),
              ValueDelegate.color(const ['Pulse', '**'], value: foreground),
            ],
          ),
          errorBuilder: (_, _, _) => CircularProgressIndicator(
            value: reduceMotion ? 0.65 : null,
            strokeWidth: size < 32 ? 2.2 : 2.8,
            color: foreground,
          ),
        ),
      ),
    );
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
    this.color = AtkPalette.clinical,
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
          backgroundColor: color ?? AtkPalette.brand,
          child: AtkCopyableIcon(
            LucideIcons.check,
            color: Colors.white,
            size: size * 0.48,
          ),
        ),
      ),
    );
  }
}

enum _SignOutPhase { signingOut, completed }

bool _signOutInProgress = false;

/// Signs out while rendering an inline circular loading indicator
/// (with no dialog or alert box) across Patient, Doctor, and Admin panels.
Future<bool> showLottieSignOutProgress({
  required BuildContext context,
  required Color accentColor,
  required Future<void> Function() onSignOut,
}) async {
  if (_signOutInProgress) return false;
  _signOutInProgress = true;

  final phase = ValueNotifier<_SignOutPhase>(_SignOutPhase.signingOut);
  final overlay = Overlay.of(context, rootOverlay: true);
  final entry = OverlayEntry(
    builder: (ctx) => Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: Material(
        color: Colors.transparent,
        child: SafeArea(
          bottom: false,
          child: _SignOutProgressBanner(
            phase: phase,
            accentColor: accentColor,
          ),
        ),
      ),
    ),
  );

  var removed = false;
  void removeOverlay() {
    if (!removed) {
      removed = true;
      entry.remove();
    }
  }

  overlay.insert(entry);
  try {
    await Future.wait([
      onSignOut(),
      Future<void>.delayed(const Duration(milliseconds: 450)),
    ]);
    phase.value = _SignOutPhase.completed;
    await Future<void>.delayed(const Duration(milliseconds: 450));
    return true;
  } catch (_) {
    return false;
  } finally {
    removeOverlay();
    phase.dispose();
    _signOutInProgress = false;
  }
}

class _SignOutProgressBanner extends StatelessWidget {
  const _SignOutProgressBanner({
    required this.phase,
    required this.accentColor,
  });

  final ValueNotifier<_SignOutPhase> phase;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<_SignOutPhase>(
      valueListenable: phase,
      builder: (context, currentPhase, _) {
        final completed = currentPhase == _SignOutPhase.completed;

        return Container(
          key: const Key('signout_progress_banner'),
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border(
              bottom: BorderSide(color: Colors.grey.shade200),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.06),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Row(
                children: [
                  if (completed)
                    const AtkCopyableIcon(
                      LucideIcons.circleCheck,
                      size: 25,
                      color: Color(0xFF059669),
                    )
                  else
                    LottieLoadingIndicator(
                      size: 30,
                      color: accentColor,
                      semanticsLabel: 'Signing out',
                    ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      completed ? 'Logged out successfully' : 'Signing out securely…',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: completed
                            ? const Color(0xFF059669)
                            : AtkPalette.ink,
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
