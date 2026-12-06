import 'package:atk/common/theme/atk_palette.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:atk/common/widgets/novtek_brand_widgets.dart';
import 'package:atk/patient/models/survey_progress.dart';
import 'package:atk/patient/pages/profile_setup_page.dart';
import 'package:atk/patient/widgets/responsive_content.dart';
import 'package:material_ui/material_ui.dart';
import 'package:atk/common/widgets/selectable_routes.dart';
import 'package:atk/common/widgets/atk_copyable_icon.dart';

const double kPatientWideBreakpoint = 760;

class PatientProfileMenu extends StatelessWidget {
  const PatientProfileMenu({
    super.key,
    required this.firstName,
    required this.color,
    required this.onLogout,
    this.onOpenAccount,
    this.onProfileUpdated,
  });

  final String firstName;
  final Color color;
  final VoidCallback onLogout;
  final VoidCallback? onOpenAccount;
  final VoidCallback? onProfileUpdated;

  @override
  Widget build(BuildContext context) {
    final initial = firstName.isNotEmpty ? firstName[0].toUpperCase() : 'P';
    return NoSplashMenuWrapper(
      child: PopupMenuButton<String>(
        tooltip: 'Profile menu',
        offset: const Offset(0, 48),
        borderRadius: BorderRadius.circular(999),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      onSelected: (value) {
        if (value == 'logout') {
          onLogout();
        }
      },
      itemBuilder: (context) => [
        const PopupMenuItem<String>(
          value: 'logout',
          child: Row(
            children: [
              AtkCopyableIcon(LucideIcons.logOut, size: 19, color: Color(0xFFE34F4F)),
              SizedBox(width: 10),
              Text(
                'Log out',
                style: TextStyle(
                  color: Color(0xFFE34F4F),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: AtkPalette.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: AtkPalette.outline),
          boxShadow: AtkPalette.cardShadow(),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 14,
              backgroundColor: color.withValues(alpha: 0.14),
              child: Text(
                initial,
                style: TextStyle(
                  fontFamily: 'Inter',
                  color: color,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
            ),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 140),
              child: Text(
                firstName,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  color: AtkPalette.ink,
                  fontWeight: FontWeight.w700,
                  fontSize: 13.5,
                ),
              ),
            ),
            const SizedBox(width: 4),
            const AtkCopyableIcon(
              LucideIcons.chevronDown,
              size: 16,
              color: AtkPalette.muted,
            ),
          ],
        ),
      ),
      ),
    );
  }
}

class PatientMobileAppBar extends StatelessWidget
    implements PreferredSizeWidget {
  const PatientMobileAppBar({
    super.key,
    required this.firstName,
  });

  final String firstName;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: Colors.white,
      foregroundColor: AtkPalette.clinicalInk,
      elevation: 0,
      scrolledUnderElevation: 1,
      centerTitle: false,
      leading: Builder(
        builder: (ctx) => IconButton(
          icon: const AtkCopyableIcon(LucideIcons.menu),
          tooltip: 'Open navigation menu',
          onPressed: () => Scaffold.of(ctx).openDrawer(),
        ),
      ),
      title: Text(
        'Welcome, $firstName',
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: AtkPalette.clinicalInk,
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
      ),
      bottom: const PreferredSize(
        preferredSize: Size.fromHeight(1),
        child: Divider(height: 1, thickness: 1, color: AtkPalette.outline),
      ),
    );
  }
}

class PatientMobileDrawer extends StatelessWidget {
  const PatientMobileDrawer({
    super.key,
    required this.firstName,
    required this.subtitle,
    required this.tab,
    required this.onTabSelected,
    required this.color,
    required this.onLogout,
    this.onProfileUpdated,
  });

  final String firstName;
  final String subtitle;
  final int tab;
  final ValueChanged<int> onTabSelected;
  final Color color;
  final VoidCallback onLogout;
  final VoidCallback? onProfileUpdated;

  static const _tabs = [
    (icon: LucideIcons.house, label: 'Home'),
    (icon: LucideIcons.list, label: 'View Progress'),
    (icon: LucideIcons.contactRound, label: 'Account'),
  ];

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.sizeOf(context);
    final drawerWidth = (screenSize.width * 0.78).clamp(240.0, 304.0);
    final isShort = screenSize.height < 480;
    final initial = firstName.isNotEmpty ? firstName[0].toUpperCase() : 'P';
    final headerText = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Welcome, $firstName',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Colors.white,
            fontSize: isShort ? 15 : 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        SizedBox(height: isShort ? 2 : 4),
        Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: const Color(0xE6FFFFFF),
            fontSize: isShort ? 12 : 13,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );

    return NoSplashMenuWrapper(
      child: Drawer(
        width: drawerWidth,
      backgroundColor: Colors.white,
      child: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  Container(
                    padding: isShort
                        ? const EdgeInsets.fromLTRB(16, 12, 16, 12)
                        : const EdgeInsets.fromLTRB(20, 24, 20, 20),
                    decoration: const BoxDecoration(
                      gradient: AtkPalette.patientHeroGradient,
                    ),
                    child: isShort
                        ? Row(
                            children: [
                              CircleAvatar(
                                radius: 18,
                                backgroundColor: Colors.white,
                                child: Text(
                                  initial,
                                  style: TextStyle(
                                    color: color,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(child: headerText),
                              const SizedBox(width: 8),
                              const NovtekLogoIcon(size: 24),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  CircleAvatar(
                                    radius: 24,
                                    backgroundColor: Colors.white,
                                    child: Text(
                                      initial,
                                      style: TextStyle(
                                        color: color,
                                        fontSize: 20,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  const NovtekLogoIcon(size: 32),
                                ],
                              ),
                              const SizedBox(height: 14),
                              headerText,
                            ],
                          ),
                  ),
                  SizedBox(height: isShort ? 4 : 8),
                  for (var i = 0; i < _tabs.length; i++)
                    ListTile(
                      dense: isShort,
                      selected: tab == i,
                      selectedTileColor: color.withValues(alpha: 0.08),
                      leading: AtkCopyableIcon(
                        _tabs[i].icon,
                        color: tab == i ? color : AtkPalette.muted,
                      ),
                      title: Text(
                        _tabs[i].label,
                        style: TextStyle(
                          color: tab == i ? color : const Color(0xFF1E293B),
                          fontWeight: tab == i
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                      onTap: () {
                        Navigator.pop(context);
                        onTabSelected(i);
                      },
                    ),
                  Divider(height: isShort ? 12 : 24),
                  ListTile(
                    dense: isShort,
                    leading: AtkCopyableIcon(LucideIcons.arrowLeftRight, color: color),
                    title: const Text('Switch Path'),
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.pushNamed(context, '/path_selection');
                    },
                  ),
                  ListTile(
                    dense: isShort,
                    leading: AtkCopyableIcon(LucideIcons.userRound, color: color),
                    title: const Text('Edit Profile'),
                    onTap: () async {
                      final navigator = Navigator.of(context);
                      navigator.pop();
                      final saved = await navigator.push<bool>(
                        SelectablePageRoute(
                          builder: (_) => const ProfileSetupPage(isEditing: true),
                        ),
                      );
                      if (saved == true) {
                        onProfileUpdated?.call();
                      }
                    },
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            ListTile(
              dense: isShort,
              leading: const AtkCopyableIcon(
                LucideIcons.logOut,
                color: Color(0xFFE34F4F),
              ),
              title: const Text(
                'Log out',
                style: TextStyle(
                  color: Color(0xFFE34F4F),
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: () {
                Navigator.pop(context);
                onLogout();
              },
            ),
          ],
        ),
      ),
    ),
    );
  }
}

class PatientDashboard extends StatelessWidget {
  const PatientDashboard({
    super.key,
    required this.tab,
    required this.onTabSelected,
    required this.color,
    required this.home,
    required this.progress,
    required this.account,
    required this.onLogout,
    this.name,
    this.title = 'Novtek ATK',
    this.onProfileUpdated,
  });

  final int tab;
  final ValueChanged<int> onTabSelected;
  final Color color;
  final Widget home;
  final Widget progress;
  final Widget account;
  final VoidCallback onLogout;
  final String? name;
  final String title;
  final VoidCallback? onProfileUpdated;

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= kPatientWideBreakpoint;
    final firstName = formatPatientFirstName(name);
    return Scaffold(
      backgroundColor: AtkPalette.canvas,
      appBar: isWide
          ? null
          : PatientMobileAppBar(
              firstName: firstName,
            ),
      drawer: isWide
          ? null
          : PatientMobileDrawer(
              firstName: firstName,
              subtitle: title,
              tab: tab,
              onTabSelected: onTabSelected,
              color: color,
              onLogout: onLogout,
              onProfileUpdated: onProfileUpdated,
            ),
      body: SafeArea(
        child: IndexedStack(index: tab, children: [home, progress, account]),
      ),
      bottomNavigationBar: isWide
          ? Container(
              decoration: const BoxDecoration(
                color: AtkPalette.surface,
                border: Border(top: BorderSide(color: AtkPalette.outline)),
              ),
              child: NoSplashMenuWrapper(
                child: BottomNavigationBar(
                  currentIndex: tab,
                  onTap: onTabSelected,
                  type: BottomNavigationBarType.fixed,
                  backgroundColor: AtkPalette.surface,
                  elevation: 0,
                  selectedItemColor: color,
                  unselectedItemColor: AtkPalette.muted,
                  selectedLabelStyle: const TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                  unselectedLabelStyle: const TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w500,
                    fontSize: 12,
                  ),
                  items: const [
                    BottomNavigationBarItem(
                      icon: AtkCopyableIcon(LucideIcons.house),
                      label: 'Home',
                    ),
                    BottomNavigationBarItem(
                      icon: AtkCopyableIcon(LucideIcons.list),
                      label: 'View Progress',
                    ),
                    BottomNavigationBarItem(
                      icon: AtkCopyableIcon(LucideIcons.contactRound),
                      label: 'Account',
                    ),
                  ],
                ),
              ),
            )
          : null,
    );
  }
}

class DashboardActionTile extends StatelessWidget {
  const DashboardActionTile({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: NoSplashInkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [color, Color.lerp(color, AtkPalette.ink, 0.22)!],
            ),
            borderRadius: BorderRadius.circular(18),
            boxShadow: AtkPalette.elevatedShadow(color),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.22),
                  ),
                ),
                child: AtkCopyableIcon(icon, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      description,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        color: Colors.white.withValues(alpha: 0.86),
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                ),
                child: const AtkCopyableIcon(
                  LucideIcons.arrowRight,
                  color: Colors.white,
                  size: 18,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Formats a patient's display name or email into a capitalized first name for greetings.
String formatPatientFirstName(String? rawName, {String? fallbackEmail}) {
  final trimmedName = rawName?.trim() ?? '';
  if (trimmedName.isNotEmpty && !trimmedName.contains('@')) {
    final firstToken = trimmedName.split(RegExp(r'\s+')).first;
    if (firstToken.isNotEmpty) {
      return '${firstToken[0].toUpperCase()}${firstToken.substring(1)}';
    }
  }

  final emailSource = trimmedName.contains('@')
      ? trimmedName
      : (fallbackEmail?.trim() ?? '');
  if (emailSource.isEmpty) return 'Participant';

  final localPart = emailSource.contains('@')
      ? emailSource.split('@').first
      : emailSource;
  final parts = localPart.split(RegExp(r'[._+\-\s]'));
  var candidate = parts.first.replaceAll(RegExp(r'\d'), '');
  final camelMatch = RegExp(r'^([a-zA-Z]+?)(?=[A-Z])').firstMatch(candidate);
  if (camelMatch != null && camelMatch.group(1)!.isNotEmpty) {
    candidate = camelMatch.group(1)!;
  }
  final lower = candidate.toLowerCase();
  const commonSuffixes = [
    'agrawal',
    'agarwal',
    'jaipur',
    'kumar',
    'singh',
    'sharma',
    'gupta',
    'patel',
    'verma',
    'yadav',
    'shah',
    'jain',
    'mehta',
    'joshi',
  ];
  for (final suffix in commonSuffixes) {
    if (lower.length > suffix.length && lower.endsWith(suffix)) {
      final prefix = lower.substring(0, lower.length - suffix.length);
      if (prefix.length >= 3) {
        candidate = prefix;
        break;
      }
    }
  }
  if (lower.startsWith('atulya')) candidate = 'atulya';
  if (candidate.isEmpty) return 'Participant';
  return '${candidate[0].toUpperCase()}${candidate.substring(1).toLowerCase()}';
}

class PatientDashboardHome extends StatelessWidget {
  const PatientDashboardHome({
    super.key,
    required this.name,
    required this.category,
    required this.categoryIcon,
    required this.completedSurveys,
    required this.totalAnswers,
    required this.surveyDays,
    required this.quote,
    required this.onLogout,
    required this.actions,
    this.daysLabel = 'Survey Days',
    this.onOpenAccount,
    this.onProfileUpdated,
  });

  static const _primary = AtkPalette.clinical;
  static const _dark = AtkPalette.clinicalInk;
  static const _red = Color(0xFFC44536);

  final String? name;
  final String category;
  final IconData categoryIcon;
  final int completedSurveys;
  final int totalAnswers;
  final int surveyDays;
  final String daysLabel;
  final String quote;
  final VoidCallback onLogout;
  final List<Widget> actions;
  final VoidCallback? onOpenAccount;
  final VoidCallback? onProfileUpdated;

  @override
  Widget build(BuildContext context) {
    final first = formatPatientFirstName(name);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isWide = screenWidth >= kPatientWideBreakpoint;
    final horizontalPadding = screenWidth < 400 ? 16.0 : 24.0;
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    return ResponsiveContent(
      maxWidth: 1400,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          horizontalPadding,
          24,
          horizontalPadding,
          40,
        ),
        children: [
          // ---- hero welcome header ----
          Container(
            padding: EdgeInsets.all(isWide ? 24 : 18),
            decoration: BoxDecoration(
              color: AtkPalette.surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AtkPalette.outline),
              boxShadow: AtkPalette.cardShadow(),
            ),
            child: Row(
              children: [
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [_primary, AtkPalette.cyan],
                    ),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: _primary.withValues(alpha: 0.25),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const AtkCopyableIcon(
                    LucideIcons.flower2,
                    color: Colors.white,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Welcome, $first',
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          color: AtkPalette.ink,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 7),
                      _CategoryChip(
                        label: category,
                        icon: categoryIcon,
                        onTap: () =>
                            Navigator.pushNamed(context, '/path_selection'),
                      ),
                    ],
                  ),
                ),
                if (isWide)
                  PatientProfileMenu(
                    firstName: first,
                    color: _primary,
                    onLogout: onLogout,
                    onOpenAccount: onOpenAccount,
                    onProfileUpdated: onProfileUpdated,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 22),

          // ---- stats ----
          LayoutBuilder(
            builder: (context, constraints) {
              final stackStats =
                  constraints.maxWidth < 340 ||
                  (textScale >= 1.3 && constraints.maxWidth < 440);
              final tiles = [
                DashboardStatTile(
                  icon: LucideIcons.clipboardCheck,
                  label: 'Surveys Completed',
                  value: '$completedSurveys',
                  color: _primary,
                ),
                DashboardStatTile(
                  icon: LucideIcons.messagesSquare,
                  label: 'Total Answers',
                  value: '$totalAnswers',
                  color: _red,
                ),
                DashboardStatTile(
                  icon: LucideIcons.calendar,
                  label: daysLabel,
                  value: '$surveyDays',
                  color: _dark,
                ),
              ];
              if (stackStats) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < tiles.length; i++) ...[
                      if (i > 0) const SizedBox(height: 12),
                      tiles[i],
                    ],
                  ],
                );
              }
              return Row(
                children: [
                  for (var i = 0; i < tiles.length; i++) ...[
                    if (i > 0) const SizedBox(width: 12),
                    Expanded(child: tiles[i]),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: 28),

          // ---- quote ----
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AtkPalette.clinicalTint, AtkPalette.surface],
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: _primary.withValues(alpha: 0.2),
              ),
              boxShadow: AtkPalette.cardShadow(_primary),
            ),
            child: Row(
              children: [
                Container(
                  width: 4,
                  height: 44,
                  decoration: BoxDecoration(
                    color: _primary,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'DAILY REFLECTION',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.9,
                          color: _primary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '"$quote"',
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          color: AtkPalette.ink,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          fontStyle: FontStyle.italic,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                AtkCopyableIcon(
                  LucideIcons.quote,
                  color: _primary.withValues(alpha: 0.28),
                  size: 32,
                ),
              ],
            ),
          ),
          const SizedBox(height: 26),

          // ---- actions ----
          const Text(
            'Actions',
            style: TextStyle(
              color: _dark,
              fontSize: 22,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 16),
          ...actions,
        ],
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.onTap,
    required this.label,
    required this.icon,
  });
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: NoSplashInkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0x1A197278),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0x4D197278)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AtkCopyableIcon(icon, size: 14, color: AtkPalette.clinical),
              SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    color: AtkPalette.clinical,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
              SizedBox(width: 4),
              AtkCopyableIcon(LucideIcons.arrowLeftRight, size: 14, color: AtkPalette.clinical),
            ],
          ),
        ),
      ),
    );
  }
}

class DashboardStatTile extends StatelessWidget {
  const DashboardStatTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 14),
      decoration: BoxDecoration(
        color: AtkPalette.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AtkPalette.outline),
        boxShadow: AtkPalette.cardShadow(),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: color.withValues(alpha: 0.16)),
            ),
            child: AtkCopyableIcon(icon, color: color, size: 20),
          ),
          const SizedBox(height: 12),
          Text(
            value,
            style: TextStyle(
              fontFamily: 'Inter',
              color: AtkPalette.ink,
              fontSize: 26,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Inter',
              color: AtkPalette.muted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              height: 1.25,
            ),
          ),
        ],
      ),
    );
  }
}

/// Shared View Progress section displaying completed count, scores,
/// recent history, and the past 10 assessment history with Q&A details.
class AssessmentProgressSection extends StatelessWidget {
  const AssessmentProgressSection({
    super.key,
    required this.summary,
    this.headingColor = AtkPalette.clinicalInk,
  });

  final SurveyProgressSummary summary;
  final Color headingColor;

  static Color _statusColor(String status) => switch (status) {
    'Completed' => AtkPalette.clinical,
    'In progress' => const Color(0xFFD97706),
    'Pending' => AtkPalette.muted,
    _ when status.startsWith('Locked') => AtkPalette.muted,
    _ => const Color(0xFF0284C7),
  };

  static String _formatTimestamp(String? raw) {
    if (raw == null || raw.trim().isEmpty) return 'Not recorded';
    final dt = DateTime.tryParse(raw.trim())?.toLocal();
    if (dt == null) return raw;
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}, $hh:$mm';
  }

  static void _openHistoryDetailsDialog(
    BuildContext context,
    PatientHistoryItem item,
  ) {
    final statusColor = _statusColor(item.status);
    showSelectableDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640, maxHeight: 720),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: AtkCopyableIcon(
                        LucideIcons.clipboardList,
                        color: statusColor,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: AtkPalette.ink,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _formatTimestamp(item.completedAt ?? item.updatedAt ?? item.createdAt),
                            style: const TextStyle(
                              fontSize: 12,
                              color: AtkPalette.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const AtkCopyableIcon(LucideIcons.x),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _StatusPill(status: item.status),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: AtkPalette.brandTint,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'Score: ${item.score} pts',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AtkPalette.brand,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${item.questionAnswers.length} Questions Answered',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF334155),
                        ),
                      ),
                    ),
                  ],
                ),
                const Divider(height: 24),
                const Text(
                  'Questions & Answers',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AtkPalette.ink,
                  ),
                ),
                const SizedBox(height: 10),
                Flexible(
                  child: item.questionAnswers.isEmpty
                      ? Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: AtkPalette.canvas,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AtkPalette.outline),
                          ),
                          child: const Text(
                            'No answers recorded yet for this assessment.',
                            style: TextStyle(
                              fontSize: 13,
                              color: AtkPalette.muted,
                            ),
                          ),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          itemCount: item.questionAnswers.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 10),
                          itemBuilder: (_, index) {
                            final qa = item.questionAnswers[index];
                            return Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: AtkPalette.canvas,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: AtkPalette.outline),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (qa.section.isNotEmpty) ...[
                                    Text(
                                      qa.section.toUpperCase(),
                                      style: const TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        color: AtkPalette.brand,
                                        letterSpacing: 0.4,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                  ],
                                  Text(
                                    'Q${index + 1}. ${qa.question}',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: AtkPalette.ink,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    qa.answer.isNotEmpty ? qa.answer : '—',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: AtkPalette.clinical,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
                const SizedBox(height: 14),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('Close'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final initialStatus = summary.initialInProgress
        ? 'In progress'
        : (summary.initialDone ? 'Completed' : 'Pending');
    final initialColor = _statusColor(initialStatus);

    final mentalStatus = summary.mentalInProgress
        ? 'In progress'
        : summary.mentalDone
        ? 'Completed'
        : summary.mentalUnlocked
        ? 'Pending'
        : 'Locked (Score ${summary.unlockScore}+ in Initial)';
    final mentalColor = _statusColor(mentalStatus);

    final detailedStatus = summary.detailedInProgress
        ? 'In progress'
        : summary.detailedDone
        ? 'Completed'
        : summary.detailedUnlocked
        ? 'Pending'
        : 'Locked (Score ${summary.unlockScore}+ in Initial)';
    final detailedColor = _statusColor(detailedStatus);

    final recent =
        summary.recentHistory ??
        (summary.history.isNotEmpty ? summary.history.first : null);
    final pastTen = summary.history.take(10).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Text(
              'Assessment Scores',
              style: TextStyle(
                color: headingColor,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AtkPalette.clinical.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '${summary.completedSurveysCount} Completed',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AtkPalette.clinical,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey.shade200),
            boxShadow: const [
              BoxShadow(
                color: Color(0x08000000),
                blurRadius: 10,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            children: [
              _AssessmentProgressRow(
                title: 'Initial Assessment',
                status: initialStatus,
                score: summary.initialScore != null
                    ? '${summary.initialScore} pts'
                    : '—',
                color: initialColor,
                isCompleted: summary.initialDone,
              ),
              const Divider(height: 24),
              _AssessmentProgressRow(
                title: 'Mental Assessment',
                status: mentalStatus,
                score: summary.mentalScore != null
                    ? '${summary.mentalScore} pts'
                    : '—',
                color: mentalColor,
                isCompleted: summary.mentalDone,
              ),
              const Divider(height: 24),
              _AssessmentProgressRow(
                title: 'Detailed Assessment',
                status: detailedStatus,
                score: summary.detailedScore != null
                    ? '${summary.detailedScore} pts'
                    : '—',
                color: detailedColor,
                isCompleted: summary.detailedDone,
              ),
            ],
          ),
        ),
        if (recent != null) ...[
          const SizedBox(height: 24),
          Text(
            'Recent History',
            style: TextStyle(
              color: headingColor,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 10),
          _HistoryRowCard(
            item: recent,
            subtitle:
                '${_formatTimestamp(recent.completedAt ?? recent.updatedAt ?? recent.createdAt)} • ${recent.answeredCount} answers',
            onView: () => _openHistoryDetailsDialog(context, recent),
            highlighted: true,
          ),
        ],
        const SizedBox(height: 24),
        Wrap(
          spacing: 10,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Past 10 History',
              style: TextStyle(
                color: headingColor,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              '(${pastTen.length} recorded)',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.grey.shade600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (pastTen.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: const Text(
              'No survey history yet. Start an assessment to view your status, score, and Q&A details.',
              style: TextStyle(fontSize: 13, color: AtkPalette.muted),
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: pastTen.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (ctx, index) {
              final item = pastTen[index];
              return _HistoryRowCard(
                item: item,
                indexLabel: '#${index + 1}',
                subtitle:
                    '${_formatTimestamp(item.completedAt ?? item.updatedAt ?? item.createdAt)} • ${item.answeredCount} answers',
                onView: () => _openHistoryDetailsDialog(context, item),
              );
            },
          ),
      ],
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final color = AssessmentProgressSection._statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        status,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _HistoryRowCard extends StatelessWidget {
  const _HistoryRowCard({
    required this.item,
    required this.subtitle,
    required this.onView,
    this.indexLabel,
    this.highlighted = false,
  });

  final PatientHistoryItem item;
  final String subtitle;
  final VoidCallback onView;
  final String? indexLabel;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final statusColor = AssessmentProgressSection._statusColor(item.status);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: highlighted
              ? AtkPalette.clinical.withValues(alpha: 0.35)
              : Colors.grey.shade200,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x06000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: AtkCopyableIcon(
              item.status == 'Completed'
                  ? LucideIcons.circleCheck
                  : (item.status == 'In progress'
                        ? LucideIcons.timer
                        : LucideIcons.hourglass),
              color: statusColor,
              size: 18,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (indexLabel != null)
                      Text(
                        indexLabel!,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: AtkPalette.brand,
                        ),
                      ),
                    Text(
                      item.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: AtkPalette.ink,
                      ),
                    ),
                    _StatusPill(status: item.status),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AtkPalette.muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${item.score} pts',
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 14,
                  color: AtkPalette.ink,
                ),
              ),
              const SizedBox(height: 6),
              OutlinedButton.icon(
                onPressed: onView,
                style: OutlinedButton.styleFrom(
                  overlayColor: Colors.transparent,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  side: const BorderSide(color: AtkPalette.fieldOutline),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const AtkCopyableIcon(
                  LucideIcons.eye,
                  size: 15,
                  color: AtkPalette.clinical,
                ),
                label: const Text(
                  'View',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AtkPalette.clinical,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AssessmentProgressRow extends StatelessWidget {
  const _AssessmentProgressRow({
    required this.title,
    required this.status,
    required this.score,
    required this.color,
    required this.isCompleted,
  });

  final String title;
  final String status;
  final String score;
  final Color color;
  final bool isCompleted;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: AtkCopyableIcon(
            isCompleted
                ? LucideIcons.circleCheck
                : (status.startsWith('Locked')
                      ? LucideIcons.lockKeyhole
                      : LucideIcons.clock),
            color: color,
            size: 20,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: AtkPalette.clinicalInk,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                status,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
        ),
        Text(
          score,
          style: TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 16,
            color: score != '—' ? AtkPalette.clinicalInk : Colors.grey,
          ),
        ),
      ],
    );
  }
}
