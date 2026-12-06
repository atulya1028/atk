import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// Maps every Lucide icon used across Novtek ATK to a clean universal Unicode
/// symbol/emoji so icons copy and paste cleanly into any text field or external
/// app (Notes, Word, Excel, WhatsApp, Gmail) instead of dropping out or turning
/// into missing-glyph tofu boxes.
String atkIconSymbol(IconData? icon) {
  if (icon == null) return '';
  return _lucideSymbols[icon.codePoint] ?? '◆';
}

final Map<int, String> _lucideSymbols = <int, String>{
  LucideIcons.arrowLeftRight.codePoint: '⇄',
  LucideIcons.arrowRight.codePoint: '→',
  LucideIcons.atSign.codePoint: '@',
  LucideIcons.badgeCheck.codePoint: '✅',
  LucideIcons.bandage.codePoint: '🩹',
  LucideIcons.bellRing.codePoint: '🔔',
  LucideIcons.bookOpenText.codePoint: '📖',
  LucideIcons.brain.codePoint: '🧠',
  LucideIcons.briefcaseMedical.codePoint: '🩺',
  LucideIcons.brushCleaning.codePoint: '🧹',
  LucideIcons.calendar.codePoint: '📅',
  LucideIcons.calendarDays.codePoint: '📅',
  LucideIcons.chartLine.codePoint: '📈',
  LucideIcons.chartNoAxesCombined.codePoint: '📈',
  LucideIcons.chartPie.codePoint: '📊',
  LucideIcons.check.codePoint: '✓',
  LucideIcons.checkCheck.codePoint: '✓✓',
  LucideIcons.chevronDown.codePoint: '▾',
  LucideIcons.chevronLeft.codePoint: '←',
  LucideIcons.chevronRight.codePoint: '→',
  LucideIcons.circle.codePoint: '●',
  LucideIcons.circleAlert.codePoint: '⚠️',
  LucideIcons.circleCheck.codePoint: '✅',
  LucideIcons.circleDot.codePoint: '◉',
  LucideIcons.circleHelp.codePoint: '❓',
  LucideIcons.circleUserRound.codePoint: '👤',
  LucideIcons.clipboardCheck.codePoint: '📋',
  LucideIcons.clipboardCopy.codePoint: '📋',
  LucideIcons.clipboardList.codePoint: '📋',
  LucideIcons.clipboardPaste.codePoint: '📋',
  LucideIcons.clock.codePoint: '🕒',
  LucideIcons.cloud.codePoint: '☁️',
  LucideIcons.cloudCheck.codePoint: '☁️',
  LucideIcons.cloudOff.codePoint: '☁️',
  LucideIcons.compass.codePoint: '🧭',
  LucideIcons.contactRound.codePoint: '🪪',
  LucideIcons.copy.codePoint: '📋',
  LucideIcons.database.codePoint: '🗄️',
  LucideIcons.download.codePoint: '⬇️',
  LucideIcons.eye.codePoint: '👁️',
  LucideIcons.eyeOff.codePoint: '🙈',
  LucideIcons.filePenLine.codePoint: '✏️',
  LucideIcons.fileText.codePoint: '📄',
  LucideIcons.flower2.codePoint: '🌸',
  LucideIcons.folderOpen.codePoint: '📂',
  LucideIcons.gauge.codePoint: '⚙️',
  LucideIcons.gripVertical.codePoint: '⋮⋮',
  LucideIcons.heart.codePoint: '❤️',
  LucideIcons.heartHandshake.codePoint: '🤝',
  LucideIcons.heartPulse.codePoint: '💓',
  LucideIcons.hourglass.codePoint: '⏳',
  LucideIcons.house.codePoint: '🏠',
  LucideIcons.idCard.codePoint: '🪪',
  LucideIcons.info.codePoint: 'ℹ️',
  LucideIcons.keyRound.codePoint: '🔑',
  LucideIcons.layoutDashboard.codePoint: '📊',
  LucideIcons.list.codePoint: '☰',
  LucideIcons.listChecks.codePoint: '☑️',
  LucideIcons.lock.codePoint: '🔒',
  LucideIcons.lockKeyhole.codePoint: '🔒',
  LucideIcons.lockOpen.codePoint: '🔓',
  LucideIcons.logOut.codePoint: '🚪',
  LucideIcons.mail.codePoint: '✉️',
  LucideIcons.mailCheck.codePoint: '✉️',
  LucideIcons.map.codePoint: '🗺️',
  LucideIcons.mapPin.codePoint: '📍',
  LucideIcons.mars.codePoint: '♂️',
  LucideIcons.menu.codePoint: '☰',
  LucideIcons.messagesSquare.codePoint: '💬',
  LucideIcons.moon.codePoint: '🌙',
  LucideIcons.navigation.codePoint: '🧭',
  LucideIcons.pencil.codePoint: '✏️',
  LucideIcons.phone.codePoint: '📞',
  LucideIcons.plus.codePoint: '➕',
  LucideIcons.quote.codePoint: '❝',
  LucideIcons.refreshCw.codePoint: '🔄',
  LucideIcons.scissors.codePoint: '✂️',
  LucideIcons.search.codePoint: '🔍',
  LucideIcons.send.codePoint: '📤',
  LucideIcons.shapes.codePoint: '❖',
  LucideIcons.shield.codePoint: '🛡️',
  LucideIcons.shieldCheck.codePoint: '🛡️',
  LucideIcons.shieldPlus.codePoint: '🛡️',
  LucideIcons.shieldUser.codePoint: '🛡️',
  LucideIcons.siren.codePoint: '🚨',
  LucideIcons.slidersHorizontal.codePoint: '⚙️',
  LucideIcons.sparkles.codePoint: '✨',
  LucideIcons.stethoscope.codePoint: '🩺',
  LucideIcons.textSelect.codePoint: '⬚',
  LucideIcons.timer.codePoint: '⏱️',
  LucideIcons.trash2.codePoint: '🗑️',
  LucideIcons.trendingUp.codePoint: '📈',
  LucideIcons.triangleAlert.codePoint: '⚠️',
  LucideIcons.type.codePoint: '𝐓',
  LucideIcons.userCheck.codePoint: '👤',
  LucideIcons.userRound.codePoint: '👤',
  LucideIcons.userRoundPlus.codePoint: '👤',
  LucideIcons.userRoundSearch.codePoint: '👤',
  LucideIcons.usersRound.codePoint: '👥',
  LucideIcons.venus.codePoint: '♀️',
  LucideIcons.venusAndMars.codePoint: '⚧️',
  LucideIcons.x.codePoint: '✕',
};

/// Wraps any custom graphic, brand logo, or icon widget so it registers a
/// transparent, layout-neutral Unicode symbol with the enclosing [SelectionArea].
///
/// The visible [child] dictates exact dimensions (zero layout impact across all
/// text scales), while drag-selection and Select All include [symbol] cleanly.
class AtkCopyableGlyph extends StatelessWidget {
  const AtkCopyableGlyph({
    super.key,
    required this.symbol,
    required this.child,
  });

  final String symbol;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (symbol.isEmpty) return child;
    return Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned.fill(
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '$symbol ',
                    textScaler: TextScaler.noScaling,
                    maxLines: 1,
                    softWrap: false,
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.0,
                      color: Color(0x00000000),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Drop-in replacement for [Icon] that renders the exact vector icon visually
/// while remaining selectable, copyable, and pasteable as a universal Unicode
/// icon whenever selected or copied inside a [SelectionArea].
class AtkCopyableIcon extends StatelessWidget {
  const AtkCopyableIcon(
    this.icon, {
    super.key,
    this.size,
    this.color,
    this.semanticLabel,
    this.textDirection,
    this.copySymbol,
  });

  final IconData? icon;
  final double? size;
  final Color? color;
  final String? semanticLabel;
  final TextDirection? textDirection;
  final String? copySymbol;

  @override
  Widget build(BuildContext context) {
    final symbol = copySymbol ?? atkIconSymbol(icon);
    return AtkCopyableGlyph(
      symbol: symbol,
      child: Icon(
        icon,
        size: size,
        color: color,
        semanticLabel: semanticLabel,
        textDirection: textDirection,
      ),
    );
  }
}
