import 'package:atk/common/widgets/atk_icon_badge.dart';
import 'dart:async';

import 'dart:math' as math;
import 'package:atk/common/theme/atk_palette.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:atk/common/widgets/selectable_routes.dart';
import 'admin_service.dart';
import 'csv_exporter.dart';
import '../common/services/http_helpers.dart';
import '../common/widgets/novtek_brand_widgets.dart';
import '../common/widgets/lottie_progress_widgets.dart';
import '../doctor/doctor_specialization_picker.dart';
import 'package:atk/common/widgets/atk_copyable_icon.dart';

const Color _adminPrimary = AtkPalette.ink; // Slate 900
const Color _indigo600 = AtkPalette.brand;
const Color _indigo50 = AtkPalette.brandTint;
const Color _emerald600 = Color(0xFF059669);
const Color _emerald50 = Color(0xFFECFDF5);
const Color _rose600 = Color(0xFFE11D48);
const Color _rose50 = Color(0xFFFFF1F2);
const Color _amber600 = Color(0xFFD97706);
const Color _amber50 = Color(0xFFFFFBEB);

class AdminDashboardPage extends StatefulWidget {
  const AdminDashboardPage({super.key, this.initialAdmin});

  final Map<String, dynamic>? initialAdmin;

  @override
  State<AdminDashboardPage> createState() => _AdminDashboardPageState();
}

typedef _AdminDashboardState = ({
  bool isLoading,
  bool isRefreshing,
  String? error,
  Map<String, dynamic> profile,
  int submissionCount,
  int doctorCount,
  int patientCount,
  int logCount,
  int currentTab,
  bool isDrawerCollapsed,
  String currentCategory,
  String analyticsCategory,
  String surveyEditorCategory,
  String submissionSearch,
  String submissionStageFilter,
  String doctorSearch,
  String patientSearch,
  String? selectedSectionKey,
  String questionSearch,
  int busyCount,
});

class _AdminDashboardPageState extends State<AdminDashboardPage>
    with WidgetsBindingObserver {
  final _updates = StreamController<_AdminDashboardState>.broadcast();
  int _loadRequest = 0;
  int _surveyEditorRequest = 0;
  DateTime? _lastLoadedAt;
  final Set<String> _busyActionIds = <String>{};

  final TextEditingController _submissionSearchCtrl = TextEditingController();
  final TextEditingController _doctorSearchCtrl = TextEditingController();
  final TextEditingController _patientSearchCtrl = TextEditingController();
  final TextEditingController _questionSearchCtrl = TextEditingController();

  _AdminDashboardState get _currentState => (
    isLoading: _isLoading,
    isRefreshing: _isRefreshing,
    error: _error,
    profile: _adminProfile,
    submissionCount: _submissions.length,
    doctorCount: _doctors.length,
    patientCount: _patients.length,
    logCount: _logs.length,
    currentTab: _currentTab,
    isDrawerCollapsed: _isDrawerCollapsed,
    currentCategory: _currentCategory,
    analyticsCategory: _analyticsCategory,
    surveyEditorCategory: _surveyEditorCategory,
    submissionSearch: _submissionSearch,
    submissionStageFilter: _submissionStageFilter,
    doctorSearch: _doctorSearch,
    patientSearch: _patientSearch,
    selectedSectionKey: _selectedSectionKey,
    questionSearch: _questionSearch,
    busyCount: _busyActionIds.length,
  );

  void _updateState(VoidCallback update) {
    if (!mounted) return;
    update();
    if (!_updates.isClosed) {
      _updates.add(_currentState);
    }
  }

  // Navigation: 0: Dashboard, 1: Submissions, 2: Doctors, 3: Participants, 4: Analytics, 5: Survey Editor, 6: Audit Logs
  int _currentTab = 0;
  bool _isDrawerCollapsed = false;

  final String _currentCategory = ''; // Overview shows all paths together.
  final String _analyticsCategory = 'ALL';
  String _surveyEditorCategory = 'ADDICTION';

  bool _isLoading = true;
  bool _isRefreshing = false;
  bool _hasLoadedOnce = false;
  String? _error;

  Map<String, dynamic> _adminProfile = {};
  Map<String, dynamic> _stats = {};
  Map<String, dynamic> _segmentation = {};
  List<dynamic> _submissions = [];
  List<dynamic> _logs = [];
  List<dynamic> _doctors = [];
  List<dynamic> _patients = [];
  Map<String, dynamic> _analytics = {};
  Map<String, dynamic> _surveyEditor = {};

  // Submissions search & filters
  String _submissionSearch = '';
  String _submissionStageFilter = 'all';

  // Doctor search
  String _doctorSearch = '';

  // Patient search
  String _patientSearch = '';

  // Survey Editor selection
  String? _selectedSectionKey;
  String _questionSearch = '';

  // AWS Diagnostics state
  Map<String, dynamic> _diagnosticsData = {};
  String? _diagnosticsError;

  int get _riskThreshold {
    final settings = _surveyEditor['settings'];
    if (settings is Map && settings['threshold'] is num) {
      return (settings['threshold'] as num).toInt();
    }
    if (_analytics['threshold'] is num) {
      return (_analytics['threshold'] as num).toInt();
    }
    if (_stats['threshold'] is num) {
      return (_stats['threshold'] as num).toInt();
    }
    return 30;
  }

  int get _criticalThreshold {
    final settings = _surveyEditor['settings'];
    if (settings is Map && settings['criticalValue'] is num) {
      return (settings['criticalValue'] as num).toInt();
    }
    if (_analytics['criticalValue'] is num) {
      return (_analytics['criticalValue'] as num).toInt();
    }
    if (_stats['criticalValue'] is num) {
      return (_stats['criticalValue'] as num).toInt();
    }
    return 50;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.initialAdmin != null) {
      _adminProfile = Map<String, dynamic>.from(widget.initialAdmin ?? {});
    }
    _loadAllData();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshIfStale(minAge: Duration.zero);
    }
  }

  /// Refreshes dashboard data when returning from another tab or switching views
  /// so direct database edits in PostgreSQL appear without a manual page reload.
  void _refreshIfStale({Duration minAge = const Duration(seconds: 2)}) {
    if (!mounted || _isLoading || _isRefreshing) return;
    final last = _lastLoadedAt;
    if (last == null || DateTime.now().difference(last) >= minAge) {
      _loadAllData();
    }
  }

  void _selectTab(int tab) {
    _updateState(() => _currentTab = tab);
    _refreshIfStale();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _submissionSearchCtrl.dispose();
    _doctorSearchCtrl.dispose();
    _patientSearchCtrl.dispose();
    _questionSearchCtrl.dispose();
    _updates.close();
    super.dispose();
  }

  String _sectionKey(dynamic section) {
    if (section is Map) {
      final slug = (section['slug'] ?? '').toString().trim();
      if (slug.isNotEmpty) return slug;
      final name = (section['name'] ?? section['title'] ?? '').toString().trim();
      if (name.isNotEmpty) return name;
      final id = section['id']?.toString() ?? '';
      if (id.isNotEmpty) return id;
    }
    return '';
  }

  Future<void> _loadAllData() async {
    if (!mounted) return;
    final request = ++_loadRequest;
    String? token;
    try {
      token = await AdminService.getToken();
    } catch (_) {}
    if (!mounted || request != _loadRequest) return;
    if (token == null || token.isEmpty) {
      Navigator.of(context).pushNamedAndRemoveUntil('/admin', (_) => false);
      return;
    }

    _updateState(() {
      // Only show the full-screen loader on the very first load; keep existing
      // console widgets mounted during category switches and manual refreshes
      // to avoid screen flicker.
      if (!_hasLoadedOnce) {
        _isLoading = true;
      } else {
        _isRefreshing = true;
      }
      _error = null;
    });

    try {
      final partialWarnings = <String>[];
      final results = await Future.wait([
        AdminService.getStats(category: _currentCategory),
        AdminService.getDoctors(),
        AdminService.getPatients(),
        AdminService.getProfile().catchError((Object e) {
          if (e is SessionExpiredException) throw e;
          return <String, dynamic>{};
        }),
        AdminService.getSubmissions().catchError((Object e) {
          if (e is SessionExpiredException) throw e;
          partialWarnings.add('submissions');
          return _submissions;
        }),
        AdminService.getLogs().catchError((Object e) {
          if (e is SessionExpiredException) throw e;
          partialWarnings.add('logs');
          return _logs;
        }),
        AdminService.getAnalytics(category: _analyticsCategory).catchError((Object e) {
          if (e is SessionExpiredException) throw e;
          partialWarnings.add('analytics');
          return _analytics;
        }),
        AdminService.getSurveyEditor(category: _surveyEditorCategory).catchError((Object e) {
          if (e is SessionExpiredException) throw e;
          partialWarnings.add('survey editor');
          return _surveyEditor;
        }),
      ]);

      if (!mounted || request != _loadRequest) return;

      _updateState(() {
        final statsData = results[0] as Map<String, dynamic>;
        _stats = (statsData['stats'] as Map<String, dynamic>?) ?? statsData;
        _segmentation = (statsData['segmentation'] as Map<String, dynamic>?) ?? {};
        _doctors = results[1] as List<dynamic>;
        _patients = results[2] as List<dynamic>;
        if ((results[3] as Map).isNotEmpty) {
          _adminProfile = results[3] as Map<String, dynamic>;
        }
        _submissions = (results[4] as List<dynamic>)
            .where(_isCompletedSubmission)
            .toList();
        _logs = results[5] as List<dynamic>;
        _analytics = results[6] as Map<String, dynamic>;
        _surveyEditor = results[7] as Map<String, dynamic>;

        final sections = (_surveyEditor['sections'] as List<dynamic>?) ?? [];
        if (sections.isNotEmpty &&
            (_selectedSectionKey == null ||
                !sections.any((s) => _sectionKey(s) == _selectedSectionKey))) {
          _selectedSectionKey = _sectionKey(sections.first);
        }

        _lastLoadedAt = DateTime.now();
        _hasLoadedOnce = true;
        _isLoading = false;
        _isRefreshing = false;
      });
      if (partialWarnings.isNotEmpty && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Some sections failed to refresh: ${partialWarnings.join(', ')}'),
            backgroundColor: _amber600,
          ),
        );
      }
    } on SessionExpiredException {
      if (!mounted || request != _loadRequest) return;
      await AdminService.signOut();
      if (!mounted) return;
      Navigator.of(context).pushNamedAndRemoveUntil('/admin', (_) => false);
    } catch (e) {
      if (!mounted || request != _loadRequest) return;
      _updateState(() {
        if (!_hasLoadedOnce) {
          _error = e.toString().replaceFirst('Exception: ', '');
        }
        _isLoading = false;
        _isRefreshing = false;
      });
      if (_hasLoadedOnce && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Refresh failed: ${e.toString().replaceFirst('Exception: ', '')}'),
            backgroundColor: _rose600,
          ),
        );
      }
    }
  }

  Future<void> _loadSurveyEditor() async {
    final request = ++_surveyEditorRequest;
    try {
      final data = await AdminService.getSurveyEditor(category: _surveyEditorCategory);
      if (mounted && request == _surveyEditorRequest) {
        _updateState(() {
          _surveyEditor = data;
          final sections = (_surveyEditor['sections'] as List<dynamic>?) ?? [];
          if (sections.isNotEmpty &&
              !sections.any((s) => _sectionKey(s) == _selectedSectionKey)) {
            _selectedSectionKey = _sectionKey(sections.first);
          } else if (sections.isEmpty) {
            _selectedSectionKey = null;
          }
        });
      }
    } on SessionExpiredException {
      if (!mounted || request != _surveyEditorRequest) return;
      await AdminService.signOut();
      if (!mounted) return;
      Navigator.of(context).pushNamedAndRemoveUntil('/admin', (_) => false);
    } catch (e) {
      if (mounted && request == _surveyEditorRequest) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to load survey editor: ${e.toString().replaceFirst('Exception: ', '')}'),
            backgroundColor: _rose600,
          ),
        );
      }
    }
  }

  Future<void> _signOut() async {
    var signedOut = false;
    await showLottieSignOutProgress(
      context: context,
      accentColor: _rose600,
      onSignOut: () async {
        signedOut = true;
        try {
          await AdminService.signOut();
        } catch (_) {}
      },
    );

    if (signedOut && mounted) {
      Navigator.of(context).pushNamedAndRemoveUntil('/admin', (_) => false);
    }
  }

  void _selectAllInContext(BuildContext ctx) {
    SelectableRouteController.maybeOf(ctx)?.selectAll();
  }

  Future<void> _copyInContext(
    BuildContext ctx, {
    bool copyAll = false,
  }) async {
    final controller = SelectableRouteController.maybeOf(ctx);
    if (controller == null) return;
    final CopyResultKind result;
    if (copyAll) {
      result = (await controller.copyAll())
          ? CopyResultKind.all
          : CopyResultKind.none;
    } else {
      result = await controller.copySelectionOrAll();
    }
    if (!ctx.mounted || result == CopyResultKind.none) return;
    ScaffoldMessenger.maybeOf(ctx)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            result == CopyResultKind.selection
                ? 'Copied selected text & icons.'
                : 'Copied all text & icons to clipboard.',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  // =========================================================================
  // AWS DIAGNOSTICS MODAL
  // =========================================================================
  Future<void> _openAwsDiagnosticsModal() async {
    _diagnosticsError = null;
    try {
      final diag = await AdminService.getDiagnostics();
      if (mounted) _updateState(() => _diagnosticsData = diag);
    } catch (e) {
      if (mounted) {
        _updateState(() {
          _diagnosticsData = <String, dynamic>{};
          _diagnosticsError = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }

    if (!mounted) return;

    await showSelectableDialog(
      context: context,
      builder: (ctx) {
        bool isSendingTestEmail = false;
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final hasError = _diagnosticsError != null;
            final db = (_diagnosticsData['database'] as Map<String, dynamic>?) ?? {};
            final aws = (_diagnosticsData['aws'] as Map<String, dynamic>?) ?? {};
            final sys = (_diagnosticsData['system'] as Map<String, dynamic>?) ?? {};
            final mem = (sys['memoryMb'] as Map<String, dynamic>?) ?? {};
            final metrics = (_diagnosticsData['metrics'] as Map<String, dynamic>?) ?? {};
            final latency = hasError ? 'Unavailable' : (db['latencyMs'] ?? 'N/A').toString();
            final sesStatus = hasError ? 'Unavailable' : (aws['status'] ?? 'Configured').toString();
            final uptime = hasError ? 'Unavailable' : (sys['uptimeFormatted'] ?? 'N/A').toString();
            final nodeVer = hasError ? 'Unavailable' : (sys['nodeVersion'] ?? 'N/A').toString();
            final heapUsed = mem['heapUsed']?.toString() ?? 'N/A';
            final heapTotal = mem['heapTotal']?.toString() ?? 'N/A';

            return Dialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(color: hasError ? _rose50 : _indigo50, borderRadius: BorderRadius.circular(12)),
                              child: AtkCopyableIcon(
                                hasError ? LucideIcons.cloudOff : LucideIcons.cloudCheck,
                                color: hasError ? _rose600 : _indigo600,
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('AWS & Cloud Health Diagnostics', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: _adminPrimary)),
                                  Text('Live telemetry for PostgreSQL, SES Gateway & Node Host', style: TextStyle(fontSize: 12, color: Colors.grey)),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(
                                LucideIcons.copy,
                                size: 19,
                                color: _indigo600,
                              ),
                              tooltip: 'Copy diagnostics',
                              onPressed: () => _copyInContext(ctx),
                            ),
                            IconButton(
                              icon: const AtkCopyableIcon(LucideIcons.x),
                              onPressed: () => Navigator.of(ctx).pop(),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        if (hasError) ...[
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            margin: const EdgeInsets.only(bottom: 12),
                            decoration: BoxDecoration(
                              color: _rose50,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: _rose600.withValues(alpha: 0.3)),
                            ),
                            child: Text(
                              'Diagnostics unavailable: $_diagnosticsError',
                              style: const TextStyle(color: _rose600, fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],

                        // PostgreSQL Latency
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.grey.shade200),
                          ),
                          child: Row(
                            children: [
                              AtkCopyableIcon(LucideIcons.database, color: hasError ? _rose600 : _emerald600, size: 28),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('PostgreSQL Database Engine', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                    Text('Latency ping test (SELECT 1 round-trip)', style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(color: hasError ? _rose50 : _emerald50, borderRadius: BorderRadius.circular(8)),
                                child: Text(latency, style: TextStyle(fontWeight: FontWeight.bold, color: hasError ? _rose600 : _emerald600, fontSize: 13)),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),

                        // SES / SMTP
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.grey.shade200),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const AtkCopyableIcon(LucideIcons.mailCheck, color: _indigo600, size: 26),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text('Amazon SES / SMTP Gateway', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                        Text('Gateway Status: $sesStatus', style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(color: hasError ? _rose50 : _emerald50, borderRadius: BorderRadius.circular(6)),
                                    child: Text(
                                      hasError ? 'ERROR' : 'ONLINE',
                                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: hasError ? _rose600 : _emerald600),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              SizedBox(
                                width: double.infinity,
                                child: OutlinedButton.icon(
                                  icon: isSendingTestEmail
                                      ? const LottieLoadingIndicator(size: 16, color: _indigo600)
                                      : const AtkCopyableIcon(LucideIcons.send, size: 14),
                                  label: Text(isSendingTestEmail ? 'Sending Test...' : 'Send Test Verification Alert Email'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: _indigo600,
                                    overlayColor: Colors.transparent,
                                    side: const BorderSide(color: _indigo600),
                                    padding: const EdgeInsets.symmetric(vertical: 8),
                                  ),
                                  onPressed: isSendingTestEmail
                                      ? null
                                      : () async {
                                          setModalState(() => isSendingTestEmail = true);
                                          try {
                                            await AdminService.sendTestEmail();
                                            if (ctx.mounted) {
                                              ScaffoldMessenger.of(ctx).showSnackBar(
                                                const SnackBar(content: Text('Test verification alert email dispatched successfully!')),
                                              );
                                            }
                                          } catch (e) {
                                            if (ctx.mounted) {
                                              ScaffoldMessenger.of(ctx).showSnackBar(
                                                SnackBar(content: Text('Test email: ${e.toString()}'), backgroundColor: _rose600),
                                              );
                                            }
                                          } finally {
                                            if (ctx.mounted) {
                                              setModalState(() => isSendingTestEmail = false);
                                            }
                                          }
                                        },
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Container / Host Telemetry
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.grey.shade200),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Container & System Telemetry', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                              const SizedBox(height: 8),
                              SizedBox(
                                width: double.infinity,
                                child: Wrap(
                                  spacing: 12,
                                  runSpacing: 4,
                                  alignment: WrapAlignment.spaceBetween,
                                  children: [
                                    Text('Memory Heap: $heapUsed MB / $heapTotal MB', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                                    Text('Uptime: $uptime', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 4),
                              SizedBox(
                                width: double.infinity,
                                child: Wrap(
                                  spacing: 12,
                                  runSpacing: 4,
                                  alignment: WrapAlignment.spaceBetween,
                                  children: [
                                    Text('Node Engine: $nodeVer', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                                    Text('Environment: ${sys['environment'] ?? 'unknown'}', style: const TextStyle(fontSize: 12, color: _indigo600, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Totals
                        _responsiveKpiGrid(
                          cardWidth: 130,
                          mainAxisExtent: 68,
                          children: [
                            _buildMiniCounter('Total Users', '${metrics['totalUsers'] ?? _patients.length}'),
                            _buildMiniCounter('Submissions', '${metrics['totalSubmissions'] ?? _submissions.length}'),
                            _buildMiniCounter('Critical Cases', '${metrics['criticalSubmissions'] ?? 0}'),
                            _buildMiniCounter('Doctors', '${metrics['totalDoctors'] ?? _doctors.length}'),
                          ],
                        ),
                        const SizedBox(height: 20),

                        Align(
                          alignment: Alignment.centerRight,
                          child: FilledButton(
                            onPressed: () => Navigator.of(ctx).pop(),
                            style: FilledButton.styleFrom(backgroundColor: _adminPrimary, overlayColor: Colors.transparent),
                            child: const Text('Close Diagnostics'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildMiniCounter(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
      decoration: BoxDecoration(color: Colors.grey.shade50, borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.grey.shade200)),
      child: Column(
        children: [
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: _adminPrimary)),
          Text(label, style: const TextStyle(fontSize: 9, color: Colors.grey)),
        ],
      ),
    );
  }

  // =========================================================================
  // CSV EXPORTS
  // =========================================================================
  String _csvCell(dynamic value) {
    var text = (value ?? '').toString();
    if (text.isNotEmpty && RegExp(r'^[=+\-@\t\r]').hasMatch(text)) {
      text = "'$text";
    }
    return '"${text.replaceAll('"', '""')}"';
  }

  void _finishCsvExport(String filename, String content, String label) {
    final exported = CsvExporter.export(filename: filename, content: content);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          exported
              ? '$label exported successfully.'
              : 'CSV file downloads are currently supported on the Web portal.',
        ),
        backgroundColor: exported ? null : _amber600,
      ),
    );
  }

  void _exportSubmissionsCsv() {
    try {
      final buffer = StringBuffer();
      buffer.writeln('ID,Patient Name,Email,Stage,Score,Severity,Status,Triage Status,Submitted Date');
      final riskCutoff = _riskThreshold;

      for (final s in _submissions.where(_isCompletedSubmission)) {
        final score = (s['score'] as num?)?.toInt() ?? 0;
        final severity = score >= riskCutoff ? 'CRITICAL' : (score >= 21 ? 'MODERATE' : 'MILD');
        final triage = s['triage'];
        final triageStatus = s['triageStatus'] ?? (triage is Map ? triage['triageStatus'] : null) ?? 'NEW';

        buffer.writeln(
          [
            _csvCell(s['id']),
            _csvCell(s['patientName']),
            _csvCell(s['email']),
            _csvCell(s['type']),
            score,
            _csvCell(severity),
            _csvCell(s['status'] ?? 'COMPLETED'),
            _csvCell(triageStatus),
            _csvCell(s['createdAt']),
          ].join(','),
        );
      }

      _finishCsvExport(
        'ATK_Submissions_${DateTime.now().toIso8601String().substring(0, 10)}.csv',
        buffer.toString(),
        'Submissions CSV',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to export Submissions CSV: $e'), backgroundColor: _rose600),
        );
      }
    }
  }

  void _exportAnalyticsCsv() {
    try {
      final buffer = StringBuffer();
      buffer.writeln('ATK Clinical Analytics Report - Category: $_analyticsCategory');
      buffer.writeln('Generated: ${DateTime.now().toIso8601String()}');
      buffer.writeln();

      buffer.writeln('Key Metrics,Value');
      buffer.writeln('Total Completed Assessments,${_analytics['totalCompletedSubmissions'] ?? _submissions.length}');
      buffer.writeln('Critical Severity Alerts,${_analytics['criticalAlertsCount'] ?? 0}');
      buffer.writeln();

      buffer.writeln('Progression Funnel Stage,Participants,Percentage');
      final funnel = (_analytics['funnel'] as List<dynamic>?) ?? [];
      for (final f in funnel) {
        buffer.writeln('${_csvCell(f['stage'])},${f['count']},${f['pct']}%');
      }
      buffer.writeln();

      buffer.writeln('Pincode,Total Assessments,Critical Cases,Critical Ratio');
      final topPincodes = (_analytics['topPincodes'] as List<dynamic>?) ?? [];
      for (final p in topPincodes) {
        buffer.writeln('${_csvCell(p['pincode'])},${p['totalSubmissions']},${p['criticalCount']},${p['criticalRate']}%');
      }

      _finishCsvExport(
        'ATK_Analytics_${_analyticsCategory}_${DateTime.now().toIso8601String().substring(0, 10)}.csv',
        buffer.toString(),
        'Analytics CSV',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to export Analytics CSV: $e'), backgroundColor: _rose600),
        );
      }
    }
  }

  void _exportLogsCsv() {
    try {
      final buffer = StringBuffer();
      buffer.writeln('Timestamp,Action Type,Activity Details,User Email');
      for (final log in _logs) {
        buffer.writeln(
          [
            _csvCell(log['createdAt']),
            _csvCell(log['action']),
            _csvCell(log['details']),
            _csvCell(log['userEmail'] ?? log['ip']),
          ].join(','),
        );
      }
      _finishCsvExport(
        'ATK_Audit_Logs_${DateTime.now().toIso8601String().substring(0, 10)}.csv',
        buffer.toString(),
        'Audit Logs CSV',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to export Audit Logs CSV: $e'), backgroundColor: _rose600),
        );
      }
    }
  }

  Future<void> _purgeLogs() async {
    final confirmed = await showSelectableDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Purge Audit Logs', style: TextStyle(fontWeight: FontWeight.bold)),
        content: const Text('Are you sure you want to permanently clear all audit logs? This action is recorded in compliance telemetry.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: _rose600, overlayColor: Colors.transparent),
            child: const Text('Purge All'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await AdminService.purgeLogs();
        if (!mounted) return;
        _updateState(() => _logs = []);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Audit logs purged.')));
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: ${e.toString()}'), backgroundColor: _rose600));
      }
    }
  }

  // =========================================================================
  // MAIN SCAFFOLD & RESPONSIVE BUILD
  // =========================================================================
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<_AdminDashboardState>(
      stream: _updates.stream,
      initialData: _currentState,
      builder: (context, snapshot) => _buildDashboard(context, snapshot.requireData),
    );
  }

  Widget _buildDashboard(BuildContext context, _AdminDashboardState state) {
    final screenWidth = MediaQuery.of(context).size.width;
    final showSidebar = screenWidth >= 1000;

    String activeTitle = 'Clinical Command Dashboard';
    if (_currentTab == 1) activeTitle = 'Submissions & Clinical Triage';
    if (_currentTab == 2) activeTitle = 'Doctors & Clinician Coverage';
    if (_currentTab == 3) activeTitle = 'Participant Directory';
    if (_currentTab == 4) activeTitle = 'Clinical Analytics, Funnel & Hotspots';
    if (_currentTab == 5) activeTitle = 'Survey Editor & Protocol Logic';
    if (_currentTab == 6) activeTitle = 'System Audit & Security Logs';

    return Scaffold(
      backgroundColor: AtkPalette.canvas,
      drawer: showSidebar
          ? null
          : Drawer(
              width: (screenWidth * 0.78).clamp(250.0, 290.0),
              backgroundColor: AtkPalette.adminSidebar,
              child: SafeArea(
                child: _buildSidebar(state, isDrawer: true),
              ),
            ),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: showSidebar
            ? null
            : Builder(
                builder: (ctx) => IconButton(
                  icon: const AtkCopyableIcon(LucideIcons.menu, color: _adminPrimary),
                  tooltip: 'Open navigation menu',
                  onPressed: () => Scaffold.of(ctx).openDrawer(),
                ),
              ),
        title: Row(
          children: [
            const AtkIconBadge(
              icon: LucideIcons.shield,
              color: _indigo600,
              size: 32,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                activeTitle,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w800,
                  fontSize: 16.5,
                  letterSpacing: -0.25,
                  color: _adminPrimary,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: AtkPalette.surface,
        elevation: 0,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: AtkPalette.outline),
        ),
        actions: [
          if (screenWidth >= 600) ...[
            IconButton(
              key: const ValueKey('admin_select_all_button'),
              icon: const Icon(
                LucideIcons.textSelect,
                color: _adminPrimary,
                size: 20,
              ),
              tooltip: 'Select all text & icons',
              onPressed: () => _selectAllInContext(context),
            ),
            IconButton(
              key: const ValueKey('admin_copy_all_button'),
              icon: const Icon(
                LucideIcons.copy,
                color: _adminPrimary,
                size: 20,
              ),
              tooltip: 'Copy selected or all text & icons',
              onPressed: () => _copyInContext(context),
            ),
          ],
          IconButton(
            icon: state.isRefreshing
                ? const LottieLoadingIndicator(size: 18, color: _adminPrimary)
                : const AtkCopyableIcon(LucideIcons.refreshCw, color: _adminPrimary),
            tooltip: 'Refresh Data',
            onPressed: state.isRefreshing ? null : _loadAllData,
          ),

          // Admin Profile Dropdown
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: NoSplashMenuWrapper(
              child: PopupMenuButton<String>(
                tooltip: 'Profile menu',
                offset: const Offset(0, 44),
                borderRadius: BorderRadius.circular(999),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              onSelected: (value) {
                switch (value) {
                  case 'add_admin':
                    _openAddAdminDialog();
                  case 'diagnostics':
                    _openAwsDiagnosticsModal();
                  case 'select_all':
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) _selectAllInContext(context);
                    });
                  case 'copy_all':
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) _copyInContext(context, copyAll: true);
                    });
                  case 'refresh':
                    _loadAllData();
                  case 'logout':
                    _signOut();
                }
              },
              itemBuilder: (context) => [
                const PopupMenuItem<String>(
                  value: 'add_admin',
                  child: Row(
                    children: [
                      AtkCopyableIcon(
                        LucideIcons.userRoundPlus,
                        size: 19,
                        color: _indigo600,
                      ),
                      SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          'Add New Admin',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                const PopupMenuItem<String>(
                  value: 'diagnostics',
                  child: Row(
                    children: [
                      AtkCopyableIcon(
                        LucideIcons.cloud,
                        size: 19,
                        color: _indigo600,
                      ),
                      SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          'AWS Cloud Diagnostics',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                const PopupMenuItem<String>(
                  value: 'select_all',
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.textSelect,
                        size: 19,
                        color: _adminPrimary,
                      ),
                      SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          'Select All',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                const PopupMenuItem<String>(
                  value: 'copy_all',
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.copy,
                        size: 19,
                        color: _adminPrimary,
                      ),
                      SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          'Copy All',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                const PopupMenuItem<String>(
                  value: 'refresh',
                  child: Row(
                    children: [
                      AtkCopyableIcon(
                        LucideIcons.refreshCw,
                        size: 19,
                        color: _adminPrimary,
                      ),
                      SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          'Refresh Data',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                const PopupMenuDivider(),
                const PopupMenuItem<String>(
                  value: 'logout',
                  child: Row(
                    children: [
                      AtkCopyableIcon(
                        LucideIcons.logOut,
                        size: 19,
                        color: _rose600,
                      ),
                      SizedBox(width: 10),
                      Text(
                        'Log out',
                        style: TextStyle(
                          color: _rose600,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: screenWidth < 600 ? 8 : 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AtkPalette.canvas,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AtkPalette.outline),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      radius: 12,
                      backgroundColor: _indigo600.withValues(alpha: 0.12),
                      child: const AtkCopyableIcon(
                        LucideIcons.shieldUser,
                        size: 14,
                        color: _indigo600,
                      ),
                    ),
                    if (screenWidth >= 460) ...[
                      const SizedBox(width: 8),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: screenWidth < 760 ? 110 : 260,
                        ),
                        child: Text(
                          screenWidth < 600
                              ? (state.profile['fullName'] as String? ?? 'Admin')
                              : (state.profile['fullName'] != null &&
                                        (state.profile['fullName'] as String)
                                            .isNotEmpty
                                    ? '${state.profile['fullName']} (${state.profile['email'] ?? 'Super Admin'})'
                                    : (state.profile['email'] as String? ??
                                          'Novtek Admin')),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: _adminPrimary,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(width: 4),
                    const AtkCopyableIcon(
                      LucideIcons.chevronDown,
                      size: 18,
                      color: Colors.grey,
                    ),
                  ],
                ),
              ),
              ),
            ),
          ),
        ],
      ),
      body: state.isLoading
          ? const LottieLoadingView(
              message: 'Loading clinical console...',
              color: _indigo600,
            )
          : state.error != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const AtkCopyableIcon(LucideIcons.circleAlert, size: 48, color: _rose600),
                      const SizedBox(height: 12),
                      Text(state.error ?? "", style: const TextStyle(color: _rose600), textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      FilledButton(onPressed: _loadAllData, child: const Text('Retry')),
                    ],
                  ),
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Desktop Left Sidebar
                    if (showSidebar) _buildSidebar(state),

                    // Main Content Area
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: _loadAllData,
                        child: SingleChildScrollView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: EdgeInsets.all(screenWidth < 600 ? 14 : 20),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1280),
                              child: _buildActiveTabContent(),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }

  Widget _buildActiveTabContent() {
    switch (_currentTab) {
      case 0:
        return _buildOverviewTab();
      case 1:
        return _buildSubmissionsTab();
      case 2:
        return _buildDoctorsTab();
      case 3:
        return _buildPatientsTab();
      case 4:
        return _buildAnalyticsTab();
      case 5:
        return _buildSurveyEditorTab();
      case 6:
        return _buildLogsTab();
      default:
        return _buildOverviewTab();
    }
  }

  // =========================================================================
  // LEFT SIDEBAR (DESKTOP RAIL & MOBILE/TABLET DRAWER)
  // =========================================================================
  Widget _buildSidebar(_AdminDashboardState state, {bool isDrawer = false}) {
    final collapsed = !isDrawer && _isDrawerCollapsed;
    final isShort = MediaQuery.sizeOf(context).height < 480;

    final headerWidget = Container(
      height: isShort ? 56 : 68,
      padding: EdgeInsets.symmetric(horizontal: collapsed ? 8 : 16),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
      ),
      child: Row(
        mainAxisAlignment: collapsed
            ? MainAxisAlignment.center
            : MainAxisAlignment.spaceBetween,
        children: [
          if (!collapsed)
            const Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: NovtekBrandLockup(
                  iconSize: 32,
                  subtitle: 'CLINICAL ADMIN',
                  isDark: true,
                ),
              ),
            )
          else
            const NovtekLogoIcon(size: 24, isDark: true),
          IconButton(
            style: collapsed
                ? IconButton.styleFrom(
                    overlayColor: Colors.transparent,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    minimumSize: const Size(24, 24),
                    padding: EdgeInsets.zero,
                  )
                : null,
            icon: AtkCopyableIcon(
              isDrawer
                  ? LucideIcons.x
                  : (collapsed
                        ? LucideIcons.chevronRight
                        : LucideIcons.chevronLeft),
              size: 18,
              color: const Color(0xFF94A3B8),
            ),
            onPressed: isDrawer
                ? () => Navigator.of(context).pop()
                : () => _updateState(
                    () => _isDrawerCollapsed = !_isDrawerCollapsed,
                  ),
            tooltip: isDrawer
                ? 'Close menu'
                : (collapsed ? 'Expand sidebar' : 'Collapse sidebar'),
          ),
        ],
      ),
    );

    final navItems = <Widget>[
      _buildSidebarSection('CLINICAL OPERATIONS', collapsed: collapsed),
      _buildSidebarNavTile(
        label: 'Dashboard',
        icon: LucideIcons.layoutDashboard,
        isSelected: _currentTab == 0,
        collapsed: collapsed,
        isDrawer: isDrawer,
        onSelect: () => _selectTab(0),
      ),
      _buildSidebarNavTile(
        label: 'Submissions (${state.submissionCount})',
        icon: LucideIcons.clipboardList,
        isSelected: _currentTab == 1,
        collapsed: collapsed,
        isDrawer: isDrawer,
        onSelect: () => _selectTab(1),
      ),
      _buildSidebarNavTile(
        label: 'Doctors (${state.doctorCount})',
        icon: LucideIcons.briefcaseMedical,
        isSelected: _currentTab == 2,
        collapsed: collapsed,
        isDrawer: isDrawer,
        onSelect: () => _selectTab(2),
      ),

      SizedBox(height: isShort ? 8 : 14),
      _buildSidebarSection('POPULATION HEALTH', collapsed: collapsed),
      _buildSidebarNavTile(
        label: 'Participants (${state.patientCount})',
        icon: LucideIcons.usersRound,
        isSelected: _currentTab == 3,
        collapsed: collapsed,
        isDrawer: isDrawer,
        onSelect: () => _selectTab(3),
      ),
      _buildSidebarNavTile(
        label: 'Analytics & Trends',
        icon: LucideIcons.trendingUp,
        isSelected: _currentTab == 4,
        collapsed: collapsed,
        isDrawer: isDrawer,
        onSelect: () => _selectTab(4),
      ),

      SizedBox(height: isShort ? 8 : 14),
      _buildSidebarSection('SYSTEM & GOVERNANCE', collapsed: collapsed),
      _buildSidebarNavTile(
        label: 'Survey Editor',
        icon: LucideIcons.listChecks,
        isSelected: _currentTab == 5,
        collapsed: collapsed,
        isDrawer: isDrawer,
        onSelect: () => _selectTab(5),
      ),
      _buildSidebarNavTile(
        label: 'Audit Logs (${state.logCount})',
        icon: LucideIcons.bookOpenText,
        isSelected: _currentTab == 6,
        collapsed: collapsed,
        isDrawer: isDrawer,
        onSelect: () => _selectTab(6),
      ),

      SizedBox(height: isShort ? 8 : 14),
      _buildSidebarSection('CLOUD INFRASTRUCTURE', collapsed: collapsed),
      _buildSidebarNavTile(
        label: 'AWS & Cloud Health',
        icon: LucideIcons.cloud,
        iconColor: const Color(0xFF38BDF8),
        isSelected: false,
        collapsed: collapsed,
        isDrawer: isDrawer,
        badge: 'Live',
        badgeColor: const Color(0x2610B981),
        badgeTextColor: const Color(0xFF34D399),
        onSelect: _openAwsDiagnosticsModal,
      ),
    ];

    final footerWidget = Container(
      padding: EdgeInsets.all(isShort ? 8 : 12),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
      ),
      child: collapsed
          ? Tooltip(
              message: state.profile['fullName'] as String? ?? 'Novtek Admin',
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AtkPalette.adminSurface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.12),
                  ),
                ),
                alignment: Alignment.center,
                child: const Text(
                  'SA',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w800,
                    fontSize: 11,
                    color: Colors.white,
                  ),
                ),
              ),
            )
          : Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AtkPalette.adminSurface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [AtkPalette.brand, AtkPalette.cyan],
                      ),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      'SA',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w800,
                        fontSize: 11,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          state.profile['fullName'] as String? ??
                              'Novtek Admin',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          state.profile['email'] as String? ?? 'Super Admin',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 10,
                            color: Color(0xFF34D399),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );

    return Container(
      width: isDrawer ? double.infinity : (collapsed ? 76 : 254),
      decoration: BoxDecoration(
        color: AtkPalette.adminSidebar,
        border: isDrawer
            ? null
            : Border(
                right: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
              ),
      ),
      child: isShort
          ? SingleChildScrollView(
              primary: false,
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  headerWidget,
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 6,
                      horizontal: 8,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: navItems,
                    ),
                  ),
                  footerWidget,
                ],
              ),
            )
          : Column(
              children: [
                headerWidget,
                Expanded(
                  child: SingleChildScrollView(
                    primary: false,
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 10,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: navItems,
                    ),
                  ),
                ),
                footerWidget,
              ],
            ),
    );
  }

  Widget _buildSidebarSection(String title, {required bool collapsed}) {
    if (collapsed) {
      return Divider(
        height: 16,
        color: Colors.white.withValues(alpha: 0.08),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(left: 10, bottom: 5, top: 6),
      child: Text(
        title,
        style: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 9.5,
          fontWeight: FontWeight.w800,
          color: Color(0xFF64748B),
          letterSpacing: 1.0,
        ),
      ),
    );
  }

  Widget _buildSidebarNavTile({
    required String label,
    required IconData icon,
    required bool isSelected,
    required bool collapsed,
    required bool isDrawer,
    required VoidCallback onSelect,
    Color? iconColor,
    String? badge,
    Color? badgeColor,
    Color? badgeTextColor,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Tooltip(
        message: collapsed ? label : '',
        child: Material(
          color: isSelected
              ? AtkPalette.brandBright.withValues(alpha: 0.24)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
          child: NoSplashInkWell(
            onTap: () {
              if (isDrawer) Navigator.of(context).pop();
              onSelect();
            },
            borderRadius: BorderRadius.circular(11),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(11),
                border: isSelected
                    ? Border.all(
                        color: AtkPalette.brandBright.withValues(alpha: 0.45),
                      )
                    : null,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
              child: Row(
                mainAxisAlignment: collapsed
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                children: [
                  AtkCopyableIcon(
                    icon,
                    size: 18,
                    color:
                        iconColor ??
                        (isSelected
                            ? Colors.white
                            : const Color(0xFF94A3B8)),
                  ),
                  if (!collapsed) ...[
                    const SizedBox(width: 11),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12.5,
                          fontWeight: isSelected
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: isSelected
                              ? Colors.white
                              : const Color(0xFFCBD5E1),
                        ),
                      ),
                    ),
                    if (badge != null) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: badgeColor ?? AtkPalette.adminSurface,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          badge,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            color: badgeTextColor ?? Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // =========================================================================
  // TAB 0: DASHBOARD OVERVIEW (EZY-ZIP MATCH)
  // =========================================================================
  int get _malePatientCount {
    final fromStats = (_stats['maleCount'] as num?)?.toInt();
    if (fromStats != null && fromStats > 0) return fromStats;
    return _patients.where((p) {
      final g = (p['gender'] ?? '').toString().toLowerCase().trim();
      return g == 'male' || g == 'm';
    }).length;
  }

  int get _femalePatientCount {
    final fromStats = (_stats['femaleCount'] as num?)?.toInt();
    if (fromStats != null && fromStats > 0) return fromStats;
    return _patients.where((p) {
      final g = (p['gender'] ?? '').toString().toLowerCase().trim();
      return g == 'female' || g == 'f';
    }).length;
  }

  List<Map<String, dynamic>> _getGenderDistributionFromPatients() {
    int male = 0;
    int female = 0;
    int other = 0;
    for (final p in _patients) {
      final g = (p['gender'] ?? '').toString().toLowerCase().trim();
      if (g == 'male' || g == 'm') {
        male++;
      } else if (g == 'female' || g == 'f') {
        female++;
      } else if (g.isNotEmpty) {
        other++;
      }
    }
    return [
      {'label': 'Male', 'count': male, 'value': male},
      {'label': 'Female', 'count': female, 'value': female},
      {'label': 'Non-Binary', 'count': 0, 'value': 0},
      {'label': 'Other', 'count': other, 'value': other},
    ];
  }

  Widget _responsiveSectionHeader({
    required String title,
    required String subtitle,
    required Widget trailing,
  }) {
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        spacing: 12,
        runSpacing: 10,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: _adminPrimary,
                ),
              ),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey,
                ),
              ),
            ],
          ),
          trailing,
        ],
      ),
    );
  }

  Widget _responsivePanels({
    required List<Widget> children,
    double breakpoint = 760,
    double gap = 12,
    List<int>? flexes,
    CrossAxisAlignment rowCrossAxis = CrossAxisAlignment.start,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < breakpoint) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) SizedBox(height: gap),
                children[i],
              ],
            ],
          );
        }
        return Row(
          crossAxisAlignment: rowCrossAxis,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) SizedBox(width: gap),
              Expanded(flex: flexes != null ? flexes[i] : 1, child: children[i]),
            ],
          ],
        );
      },
    );
  }

  Widget _responsiveKpiGrid({
    required List<Widget> children,
    double? cardWidth,
    int maxColumns = 5,
    double spacing = 12,
    double mainAxisExtent = 118,
  }) {
    final textScale = math.max(1.0, MediaQuery.textScalerOf(context).scale(1));
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 1152.0;
        final effectiveWidth = maxWidth / textScale;
        final int targetCols;
        if (cardWidth != null) {
          targetCols = math.max(
            1,
            math.min(
              maxColumns,
              ((effectiveWidth + spacing) / (cardWidth + spacing)).floor(),
            ),
          );
        } else if (effectiveWidth >= 960) {
          targetCols = math.min(maxColumns, 5);
        } else if (effectiveWidth >= 760) {
          targetCols = math.min(maxColumns, 4);
        } else if (effectiveWidth >= 560) {
          targetCols = math.min(maxColumns, 3);
        } else if (effectiveWidth >= 340) {
          targetCols = math.min(maxColumns, 2);
        } else {
          targetCols = 1;
        }
        final columns = math.max(
          1,
          math.min(targetCols, children.isEmpty ? 1 : children.length),
        );
        final resolvedWidth = math.max(
          0.0,
          ((maxWidth - spacing * (columns - 1)) / columns).floorToDouble(),
        );
        return SizedBox(
          width: maxWidth,
          child: Wrap(
            spacing: spacing,
            runSpacing: spacing,
            children: [
              for (final child in children)
                SizedBox(
                  width: resolvedWidth,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: mainAxisExtent * textScale,
                    ),
                    child: child,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _fixedCardWrap({
    required List<Widget> children,
    int maxColumns = 3,
    double gap = 12,
  }) {
    final textScale = math.max(1.0, MediaQuery.textScalerOf(context).scale(1));
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 1152.0;
        final effectiveWidth = maxWidth / textScale;
        final int targetCols;
        if (effectiveWidth >= 820) {
          targetCols = math.min(maxColumns, 3);
        } else if (effectiveWidth >= 520) {
          targetCols = math.min(maxColumns, 2);
        } else {
          targetCols = 1;
        }
        final columns = math.max(
          1,
          math.min(targetCols, children.isEmpty ? 1 : children.length),
        );
        final resolvedWidth = math.max(
          0.0,
          ((maxWidth - gap * (columns - 1)) / columns).floorToDouble(),
        );
        return SizedBox(
          width: maxWidth,
          child: Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final child in children)
                SizedBox(
                  width: resolvedWidth,
                  child: child,
                ),
            ],
          ),
        );
      },
    );
  }

  bool _isCompletedSubmission(dynamic s) {
    if (s is! Map) return false;
    final status = (s['status'] ?? '').toString().trim().toUpperCase();
    if (status == 'IN_PROGRESS' || status == 'PENDING') return false;
    if (s.containsKey('completedAt') && s['completedAt'] == null) return false;
    return true;
  }

  List<dynamic> get _categoryFilteredSubmissions {
    final completed = _submissions.where(_isCompletedSubmission);
    late final List<dynamic> filtered;
    if (_currentCategory == 'ADDICTION') {
      filtered = completed
          .where((s) => s['type'] == 'INITIAL' || s['type'] == 'DETAILED')
          .toList();
    } else if (_currentCategory == 'MENTAL') {
      filtered = completed
          .where((s) => (s['type'] ?? '').toString().contains('MENTAL'))
          .toList();
    } else {
      filtered = completed.toList();
    }

    filtered.sort((a, b) {
      final aMap = a as Map<String, dynamic>;
      final bMap = b as Map<String, dynamic>;
      final aScore = (aMap['score'] as num?)?.toInt() ?? 0;
      final bScore = (bMap['score'] as num?)?.toInt() ?? 0;
      final aCritical =
          (aMap['type'] ?? '').toString() == 'DETAILED' &&
          aScore >= _criticalThreshold;
      final bCritical =
          (bMap['type'] ?? '').toString() == 'DETAILED' &&
          bScore >= _criticalThreshold;

      if (aCritical != bCritical) return aCritical ? -1 : 1;
      if (aScore != bScore) return bScore.compareTo(aScore);
      return (bMap['createdAt'] ?? '').toString().compareTo(
        (aMap['createdAt'] ?? '').toString(),
      );
    });
    return filtered;
  }

  Future<void> _openAddAdminDialog() async {
    final createdEmail = await showSelectableDialog<String>(
      context: context,
      builder: (_) => const _AddAdminDialog(),
    );
    if (createdEmail == null || !mounted) return;
    await _loadAllData();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Admin account created for $createdEmail. They can sign in now to view progress.',
        ),
        backgroundColor: _emerald600,
      ),
    );
  }

  Future<void> _confirmDeleteAdmin(Map<String, dynamic> admin) async {
    final id = (admin['id'] ?? '').toString();
    final email = (admin['email'] ?? '').toString();
    final name = (admin['fullName'] ?? 'Administrator').toString();
    if (id.isEmpty) return;

    final confirmed = await showSelectableDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Remove Administrator',
          style: TextStyle(fontWeight: FontWeight.w800, color: _adminPrimary),
        ),
        content: Text(
          'Remove admin access for $name ($email)? They will no longer be able to sign in to the Admin Portal.',
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(overlayColor: Colors.transparent),
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: _rose600,
              overlayColor: Colors.transparent,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await AdminService.deleteAdmin(id);
      if (!mounted) return;
      await _loadAllData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Removed administrator $email.'),
          backgroundColor: _adminPrimary,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: _rose600,
        ),
      );
    }
  }

  void _showRegisteredAdminsDialog(int registeredAdminsCount) {
    final currentEmail = (_adminProfile['email'] ?? '').toString().trim().toLowerCase();
    final adminsRaw = (_stats['admins'] as List<dynamic>?) ?? const [];
    final admins = adminsRaw.isNotEmpty
        ? adminsRaw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : [
            if ((_adminProfile['email'] ?? '').toString().isNotEmpty)
              {
                'fullName': _adminProfile['fullName'] ?? 'Administrator',
                'email': _adminProfile['email'],
                'isCurrentUser': true,
              },
          ];

    showSelectableDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480, maxHeight: 560),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const AtkCopyableIcon(LucideIcons.shieldUser, color: _indigo600, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Registered Admins ($registeredAdminsCount)',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: _adminPrimary),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        LucideIcons.copy,
                        size: 18,
                        color: _indigo600,
                      ),
                      tooltip: 'Copy admins list',
                      onPressed: () => _copyInContext(ctx),
                    ),
                    IconButton(
                      icon: const AtkCopyableIcon(LucideIcons.x, color: Colors.grey),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'All listed administrators can sign in on /admin using their email or username to monitor progress.',
                  style: TextStyle(fontSize: 12, color: AtkPalette.muted),
                ),
                const SizedBox(height: 14),
                if (admins.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('No admin directory details available.'),
                  )
                else
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: admins.map((admin) {
                          final email = (admin['email'] ?? '').toString();
                          final username = (admin['username'] ??
                                  (email.contains('@') ? email.split('@').first : email))
                              .toString();
                          final isCurrent = admin['isCurrentUser'] == true ||
                              (currentEmail.isNotEmpty &&
                                  email.trim().toLowerCase() == currentEmail);
                          final canDelete = !isCurrent &&
                              admins.length > 1 &&
                              (admin['id'] ?? '').toString().isNotEmpty;
                          return Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AtkPalette.canvas,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: AtkPalette.outline),
                            ),
                            child: Row(
                              children: [
                                const AtkCopyableIcon(LucideIcons.shieldCheck, size: 18, color: _indigo600),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            (admin['fullName'] ?? 'Administrator').toString(),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 13,
                                              color: _adminPrimary,
                                            ),
                                          ),
                                          if (isCurrent)
                                            Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: _emerald50,
                                                borderRadius: BorderRadius.circular(6),
                                              ),
                                              child: const Text(
                                                'You',
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w700,
                                                  color: _emerald600,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                      Text(
                                        email,
                                        style: const TextStyle(fontSize: 11, color: AtkPalette.muted),
                                      ),
                                      if (username.isNotEmpty)
                                        Text(
                                          'Username: $username',
                                          style: const TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w600,
                                            color: Color(0xFF94A3B8),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                if (canDelete)
                                  IconButton(
                                    tooltip: 'Remove administrator',
                                    style: IconButton.styleFrom(
                                      overlayColor: Colors.transparent,
                                    ),
                                    icon: const AtkCopyableIcon(
                                      LucideIcons.trash2,
                                      size: 18,
                                      color: _rose600,
                                    ),
                                    onPressed: () {
                                      Navigator.of(ctx).pop();
                                      _confirmDeleteAdmin(admin);
                                    },
                                  ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      TextButton(
                        style: TextButton.styleFrom(overlayColor: Colors.transparent),
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: const Text('Close'),
                      ),
                      FilledButton.icon(
                        key: const ValueKey('admin_dialog_add_new_admin_button'),
                        style: FilledButton.styleFrom(
                          backgroundColor: _indigo600,
                          foregroundColor: Colors.white,
                          overlayColor: Colors.transparent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          _openAddAdminDialog();
                        },
                        icon: const AtkCopyableIcon(LucideIcons.userRoundPlus, size: 16),
                        label: const Text('Add New Admin'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOverviewTab() {
    final registeredPatients =
        (_stats['registeredPatientsCount'] as num?)?.toInt() ??
            (_stats['totalPatients'] as num?)?.toInt() ??
            _patients.length;
    final registeredDoctors =
        (_stats['registeredDoctorsCount'] as num?)?.toInt() ??
            (_stats['totalDoctors'] as num?)?.toInt() ??
            _doctors.length;
    final adminsListCount = (_stats['admins'] as List?)?.length ?? 0;
    final registeredAdmins =
        (_stats['registeredAdminsCount'] as num?)?.toInt() ??
            (_stats['totalAdmins'] as num?)?.toInt() ??
            (adminsListCount > 0 ? adminsListCount : 1);
    final totalUsers =
        registeredPatients + registeredDoctors + registeredAdmins;
    final initialSurvey = (_stats['initialSurveyCompleted'] as num?)?.toInt() ?? (_stats['totalStage2'] as num?)?.toInt() ?? 0;
    final active7d = (_stats['active7d'] as num?)?.toInt() ?? 0;
    final active30d = (_stats['active30d'] as num?)?.toInt() ?? 0;

    final visibleSubs = _categoryFilteredSubmissions;
    final riskCutoff = _riskThreshold;
    final criticalCount = (_stats['criticalCasesCount'] as num?)?.toInt() ??
        visibleSubs.where((s) => ((s['score'] as num?)?.toInt() ?? 0) >= riskCutoff).length;
    final addictionSubs = visibleSubs
        .where((s) => s['type'] == 'INITIAL' || s['type'] == 'DETAILED')
        .toList();
    final mentalSubs = visibleSubs
        .where((s) => (s['type'] ?? '').toString().contains('MENTAL'))
        .toList();
    final addictionUsers = (_stats['addictionUsersCount'] as num?)?.toInt() ??
        addictionSubs
            .map((s) => (s['userId'] ?? s['patientEmail'] ?? s['email'] ?? '').toString())
            .where((k) => k.isNotEmpty)
            .toSet()
            .length;
    final mentalHealthUsers = (_stats['mentalHealthUsersCount'] as num?)?.toInt() ??
        mentalSubs
            .map((s) => (s['userId'] ?? s['patientEmail'] ?? s['email'] ?? '').toString())
            .where((k) => k.isNotEmpty)
            .toSet()
            .length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _responsiveSectionHeader(
          title: 'DASHBOARD',
          subtitle: 'SYSTEM ANALYTICS OVERVIEW',
          trailing: FilledButton.icon(
            key: const ValueKey('admin_add_new_admin_button'),
            onPressed: _openAddAdminDialog,
            icon: const AtkCopyableIcon(LucideIcons.userRoundPlus, size: 16),
            label: const Text('Add New Admin'),
            style: FilledButton.styleFrom(
              backgroundColor: _indigo600,
              foregroundColor: Colors.white,
              overlayColor: Colors.transparent,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Fixed-width Summary Cards across all devices
        _responsiveKpiGrid(
          children: [
            _buildKpiCard(
              'REGISTERED USERS',
              '$totalUsers',
              '$registeredPatients PAT • $registeredDoctors DOC • $registeredAdmins ADM',
              LucideIcons.usersRound,
              _indigo600,
            ),
            _buildKpiCard(
              'STAGE 2 COMPLETED',
              '$initialSurvey',
              'VIEW DETAILS',
              LucideIcons.clipboardCheck,
              _emerald600,
              onTap: () => _selectTab(1),
            ),
            _buildKpiCard(
              'REGISTERED PATIENTS',
              '$registeredPatients',
              'ALL PATIENTS • $_malePatientCount M / $_femalePatientCount F',
              LucideIcons.userRoundSearch,
              const Color(0xFF9333EA),
              onTap: () => _selectTab(3),
            ),
            _buildKpiCard(
              'REGISTERED DOCTORS',
              '$registeredDoctors',
              'ALL DOCTORS REGISTERED',
              LucideIcons.briefcaseMedical,
              _indigo600,
              onTap: () => _selectTab(2),
            ),
            _buildKpiCard(
              'REGISTERED ADMINS',
              '$registeredAdmins',
              'PLATFORM ADMINISTRATORS • + ADD',
              LucideIcons.shieldUser,
              const Color(0xFF0F766E),
              onTap: () => _showRegisteredAdminsDialog(registeredAdmins),
            ),
            _buildKpiCard(
              'TOTAL SUBMISSIONS',
              '${visibleSubs.length}',
              'COMPLETED ASSESSMENTS',
              LucideIcons.folderOpen,
              _amber600,
            ),
            _buildKpiCard(
              'ACTIVE USERS',
              '$active7d',
              'LAST 7D ($active30d IN 30D)',
              LucideIcons.chartLine,
              _emerald600,
            ),
            _buildKpiCard(
              'ADDICTION USERS',
              '$addictionUsers',
              'UNIQUE PATIENTS',
              LucideIcons.bandage,
              const Color(0xFFEA580C),
              explanation:
                  'Counts registered patients who completed at least one initial '
                  'or detailed addiction assessment. Each patient counts once.\n\n'
                  'For example, a patient who completes both assessments adds '
                  '1 to Addiction Users and 2 to Total Submissions.',
              onTap: () => _selectTab(1),
            ),
            _buildKpiCard(
              'MENTAL USERS',
              '$mentalHealthUsers',
              'UNIQUE PATIENTS',
              LucideIcons.brain,
              const Color(0xFF0284C7),
              explanation:
                  'Counts registered patients who completed at least one mental '
                  'health assessment. Each patient counts once, even if they '
                  'completed multiple assessments. Each completed assessment '
                  'counts separately in Total Submissions.',
              onTap: () => _selectTab(1),
            ),
            _buildKpiCard(
              'SCORE',
              '$_riskThreshold / $_criticalThreshold',
              'UNLOCK / CRITICAL • SET NUMBER',
              LucideIcons.slidersHorizontal,
              _indigo600,
              onTap: () => _openEditThresholdDialog(
                'threshold',
                _riskThreshold,
                editBoth: true,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // 3 Action Cards (fixed width across devices)
        _fixedCardWrap(
          children: [
            Builder(
              builder: (_) {
                final topPin = (_analytics['topRiskArea'] ?? _stats['topRiskArea'])?.toString();
                final topPinCount = (_analytics['topRiskAreaCount'] as num?)?.toInt() ??
                    (_stats['topRiskAreaCount'] as num?)?.toInt() ??
                    0;
                final subText = topPin != null && topPin.isNotEmpty && topPinCount > 0
                    ? '$criticalCount Flagged • Top Risk Area: $topPin ($topPinCount)'
                    : '$criticalCount Submissions Flagged';
                return _buildActionNavCard(
                  title: 'CRITICAL RISK CASES',
                  subtitle: subText,
                  icon: LucideIcons.triangleAlert,
                  color: _rose600,
                  bgColor: _rose50,
                  onTap: () => _selectTab(1),
                );
              },
            ),
            _buildActionNavCard(
              title: 'CLINICIAN COVERAGE',
              subtitle: '${_doctors.length} Active Practitioners',
              icon: LucideIcons.shieldPlus,
              color: _indigo600,
              bgColor: _indigo50,
              onTap: () => _selectTab(2),
            ),
            _buildActionNavCard(
              title: 'FUNNEL & HOTSPOTS',
              subtitle: 'Cohort drop-off & area analytics',
              icon: LucideIcons.chartNoAxesCombined,
              color: _emerald600,
              bgColor: _emerald50,
              onTap: () => _selectTab(4),
            ),
          ],
        ),
        const SizedBox(height: 20),

        // Demographic Distributions (fixed width across devices)
        _fixedCardWrap(
          children: [
            _buildDistributionCard('AGE GROUP DISTRIBUTION', ((_segmentation['ageGroup'] ?? _segmentation['age']) as List<dynamic>?) ?? []),
            _buildDistributionCard('GENDER IDENTITY', (_segmentation['gender'] as List<dynamic>?) ?? _getGenderDistributionFromPatients()),
            _buildDistributionCard('MARITAL STATUS', ((_segmentation['maritalStatus'] ?? _segmentation['marital']) as List<dynamic>?) ?? []),
          ],
        ),
        const SizedBox(height: 20),

        // Recent Submissions Card
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: AtkPalette.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AtkPalette.outline),
            boxShadow: AtkPalette.cardShadow(),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text('RECENT SUBMISSIONS & ASSESSMENTS', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: _adminPrimary)),
                  TextButton(
                    onPressed: () => _updateState(() => _currentTab = 1),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            'View All Submissions',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: _indigo600),
                          ),
                        ),
                        SizedBox(width: 6),
                        AtkCopyableIcon(LucideIcons.arrowRight, size: 14, color: _indigo600),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (visibleSubs.isEmpty)
                const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('No submissions recorded yet.')))
              else
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: math.min(5, visibleSubs.length),
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (ctx, i) {
                    final sub = visibleSubs[i] as Map<String, dynamic>;
                    final score = (sub['score'] as num?)?.toInt() ?? 0;
                    final isCritical = score >= riskCutoff;

                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: LayoutBuilder(
                        builder: (_, constraints) {
                          final badgeIcon = Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(color: isCritical ? _rose50 : Colors.grey.shade100, borderRadius: BorderRadius.circular(8)),
                            child: AtkCopyableIcon(isCritical ? LucideIcons.triangleAlert : LucideIcons.clipboardList, size: 16, color: isCritical ? _rose600 : Colors.grey.shade700),
                          );
                          final detailsCol = Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(sub['patientName'] ?? 'Participant', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: _adminPrimary)),
                              Text('${sub['email'] ?? ''} • Stage: ${sub['type'] ?? 'INITIAL'}', style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                            ],
                          );
                          final scorePill = Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(color: isCritical ? _rose50 : _emerald50, borderRadius: BorderRadius.circular(6)),
                            child: Text('Score: $score ${isCritical ? '(CRITICAL)' : ''}', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: isCritical ? _rose600 : _emerald600)),
                          );
                          final viewDetailsBtn = TextButton(
                            onPressed: () => _openViewResponsesModal(sub),
                            child: const Text('View Details', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: _indigo600)),
                          );

                          if (constraints.maxWidth < 460) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    badgeIcon,
                                    const SizedBox(width: 12),
                                    Expanded(child: detailsCol),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [scorePill, viewDetailsBtn],
                                ),
                              ],
                            );
                          }

                          return Row(
                            children: [
                              badgeIcon,
                              const SizedBox(width: 12),
                              Expanded(child: detailsCol),
                              scorePill,
                              const SizedBox(width: 6),
                              viewDetailsBtn,
                            ],
                          );
                        },
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildKpiCard(
    String title,
    String val,
    String sub,
    IconData icon,
    Color color, {
    VoidCallback? onTap,
    String? explanation,
  }) {
    final content = Container(
      decoration: BoxDecoration(
        color: AtkPalette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AtkPalette.outline),
        boxShadow: AtkPalette.cardShadow(),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: Stack(
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                height: 3,
                color: color.withValues(alpha: 0.78),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 15, 14, 13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: AtkPalette.muted,
                            letterSpacing: 0.55,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      if (explanation == null)
                        AtkIconBadge(icon: icon, color: color, size: 32)
                      else
                        IconButton(
                          tooltip: 'About ${title.toLowerCase()}',
                          icon: AtkIconBadge(
                            icon: LucideIcons.info,
                            color: color,
                            size: 32,
                          ),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          onPressed: () => showSelectableDialog<void>(
                            context: context,
                            builder: (dialogContext) => AlertDialog(
                              title: Text(title),
                              content: Text(explanation),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.of(dialogContext).pop(),
                                  child: const Text('Close'),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      val,
                      maxLines: 1,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 23,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.5,
                        color: _adminPrimary,
                      ),
                    ),
                  ),
                  Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: NoSplashInkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: content,
      ),
    );
  }

  Widget _buildActionNavCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required Color bgColor,
    required VoidCallback onTap,
  }) {
    return NoSplashInkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          color: AtkPalette.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AtkPalette.outline),
          boxShadow: AtkPalette.cardShadow(),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: Container(
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: color, width: 3.5)),
            ),
            padding: const EdgeInsets.all(15),
            child: Row(
              children: [
                AtkIconBadge(
                  icon: icon,
                  color: color,
                  size: 38,
                  backgroundColor: bgColor,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w800,
                          fontSize: 11.5,
                          letterSpacing: 0.3,
                          color: _adminPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 11,
                          color: AtkPalette.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: AtkPalette.canvasWarm,
                    shape: BoxShape.circle,
                    border: Border.all(color: AtkPalette.outline),
                  ),
                  child: AtkCopyableIcon(
                    LucideIcons.chevronRight,
                    color: color,
                    size: 15,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDistributionCard(String title, List<dynamic> items) {
    var displayItems = items;
    if (displayItems.isEmpty && title.contains('GENDER')) {
      displayItems = _getGenderDistributionFromPatients();
    }
    final totalCount = displayItems.fold<int>(
      0,
      (sum, item) => sum + (((item['count'] ?? item['value']) as num?)?.toInt() ?? 0),
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AtkPalette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AtkPalette.outline),
        boxShadow: AtkPalette.cardShadow(),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: AtkPalette.muted,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              if (title.contains('GENDER'))
                const AtkCopyableIcon(
                  LucideIcons.venusAndMars,
                  size: 15,
                  color: _indigo600,
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (displayItems.isEmpty)
            const Text(
              'No data recorded',
              style: TextStyle(fontSize: 11.5, color: AtkPalette.muted),
            )
          else
            ...displayItems.map((item) {
              final label = (item['label'] ?? item['group'] ?? 'Other')
                  .toString();
              final count =
                  ((item['count'] ?? item['value']) as num?)?.toInt() ?? 0;
              final isMale = label.toLowerCase() == 'male';
              final isFemale = label.toLowerCase() == 'female';
              final ratio = totalCount > 0 ? (count / totalCount) : 0.0;
              final barColor = isFemale
                  ? const Color(0xFFEC4899)
                  : isMale
                  ? const Color(0xFF2563EB)
                  : _indigo600;

              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              if (isMale)
                                const Padding(
                                  padding: EdgeInsets.only(right: 6),
                                  child: AtkCopyableIcon(
                                    LucideIcons.mars,
                                    size: 14,
                                    color: Color(0xFF2563EB),
                                  ),
                                )
                              else if (isFemale)
                                const Padding(
                                  padding: EdgeInsets.only(right: 6),
                                  child: AtkCopyableIcon(
                                    LucideIcons.venus,
                                    size: 14,
                                    color: Color(0xFFEC4899),
                                  ),
                                ),
                              Flexible(
                                child: Text(
                                  label,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 12,
                                    color: AtkPalette.inkSecondary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: count > 0
                                ? barColor.withValues(alpha: 0.10)
                                : AtkPalette.surfaceSoft,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '$count',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: count > 0 ? barColor : AtkPalette.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: ratio.clamp(0.0, 1.0),
                        minHeight: 4,
                        backgroundColor: AtkPalette.surfaceSoft,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          count > 0 ? barColor : AtkPalette.outline,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  // =========================================================================
  // TAB 1: SUBMISSIONS & CLINICAL TRIAGE
  // =========================================================================
  Widget _buildSubmissionsTab() {
    final filtered = _categoryFilteredSubmissions.where((s) {
      final text = _submissionSearch.toLowerCase();
      final email = (s['email'] ?? '').toString().toLowerCase();
      final name = (s['patientName'] ?? '').toString().toLowerCase();
      final matchesSearch = text.isEmpty || email.contains(text) || name.contains(text);
      final matchesStage = _submissionStageFilter == 'all' || (s['type'] ?? '') == _submissionStageFilter;
      return matchesSearch && matchesStage;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _responsiveSectionHeader(
          title: 'SUBMISSIONS & TRIAGE',
          subtitle: 'CLINICAL CASE REVIEW, RISK SCORES & CLINICIAN ASSIGNMENT',
          trailing: FilledButton.icon(
            onPressed: _exportSubmissionsCsv,
            icon: const AtkCopyableIcon(LucideIcons.download, size: 16),
            label: const Text('Export CSV'),
            style: FilledButton.styleFrom(backgroundColor: _indigo600, overlayColor: Colors.transparent),
          ),
        ),
        const SizedBox(height: 14),

        // Search & Stage Filter
        _responsivePanels(
          breakpoint: 640,
          flexes: const [2, 1],
          children: [
            TextField(
              controller: _submissionSearchCtrl,
              decoration: InputDecoration(
                hintText: 'Search by participant name or email...',
                prefixIcon: const AtkCopyableIcon(LucideIcons.search, size: 18),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onChanged: (v) => _updateState(() => _submissionSearch = v),
            ),
            DropdownButtonFormField<String>(
              initialValue: _submissionStageFilter,
              isExpanded: true,
              decoration: InputDecoration(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
              items: const [
                DropdownMenuItem(value: 'all', child: Text('All Assessment Stages', overflow: TextOverflow.ellipsis)),
                DropdownMenuItem(value: 'INITIAL', child: Text('Stage 2: Initial Screening', overflow: TextOverflow.ellipsis)),
                DropdownMenuItem(value: 'DETAILED', child: Text('Stage 3: Detailed Assessment', overflow: TextOverflow.ellipsis)),
                DropdownMenuItem(value: 'MENTAL_STANDALONE', child: Text('Mental Health Module', overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) =>
                  _updateState(() => _submissionStageFilter = v ?? 'all'),
            ),
          ],
        ),
        const SizedBox(height: 14),

        if (filtered.isEmpty)
          Container(
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
            child: const Center(child: Text('No matching submissions found.')),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: filtered.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (ctx, i) {
              final sub = filtered[i] as Map<String, dynamic>;
              final id = (sub['id'] ?? '').toString();
              final score = (sub['score'] as num?)?.toInt() ?? 0;
              final isCritical =
                  sub['isCriticalRisk'] == true || score >= _riskThreshold;
              final rawSubPin = (sub['postcode'] ?? '').toString().trim();

              return Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: isCritical ? _rose600.withValues(alpha: 0.3) : Colors.grey.shade200),
                ),
                child: LayoutBuilder(
                  builder: (_, constraints) {
                    final iconBox = Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: isCritical ? _rose50 : _indigo50, borderRadius: BorderRadius.circular(8)),
                      child: AtkCopyableIcon(isCritical ? LucideIcons.triangleAlert : LucideIcons.fileText, color: isCritical ? _rose600 : _indigo600, size: 20),
                    );
                    final infoColumn = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(sub['patientName'] ?? 'Participant', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: _adminPrimary)),
                        Text('${sub['email'] ?? ''} • PIN: ${rawSubPin.isNotEmpty ? rawSubPin : 'N/A'}', style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                        const SizedBox(height: 6),
                        Text('Stage: ${sub['type'] ?? 'INITIAL'} • Submitted: ${sub['createdAt'] ?? ''}', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                      ],
                    );
                    final scoreBadge = Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: isCritical ? _rose50 : _emerald50, borderRadius: BorderRadius.circular(6)),
                      child: Text(
                        'Score: $score ${isCritical ? 'CRITICAL' : (score >= 21 ? 'MODERATE' : 'MILD')}',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: isCritical ? _rose600 : _emerald600),
                      ),
                    );
                    final isBusy = _busyActionIds.contains('sub:$id');
                    final actionsRow = Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(
                          onPressed: () => _openViewResponsesModal(sub),
                          child: const Text('View Details', style: TextStyle(fontSize: 11, color: _indigo600)),
                        ),
                        IconButton(
                          icon: isBusy
                              ? const LottieLoadingIndicator(size: 14, color: _rose600)
                              : const AtkCopyableIcon(LucideIcons.trash2, size: 16, color: _rose600),
                          tooltip: 'Delete Submission',
                          onPressed: (id.isEmpty || isBusy)
                              ? null
                              : () async {
                                  final ok = await showSelectableDialog<bool>(
                                    context: context,
                                    builder: (c) => AlertDialog(
                                      title: const Text('Delete Submission'),
                                      content: const Text('Delete this submission record permanently?'),
                                      actions: [
                                        TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Cancel')),
                                        FilledButton(onPressed: () => Navigator.of(c).pop(true), style: FilledButton.styleFrom(backgroundColor: _rose600, overlayColor: Colors.transparent), child: const Text('Delete')),
                                      ],
                                    ),
                                  );
                                  if (ok == true) {
                                    _updateState(() => _busyActionIds.add('sub:$id'));
                                    try {
                                      await AdminService.deleteSubmission(id);
                                      if (mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(content: Text('Submission deleted successfully.')),
                                        );
                                      }
                                      await _loadAllData();
                                    } catch (e) {
                                      if (mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(content: Text('Error deleting submission: ${e.toString().replaceFirst('Exception: ', '')}'), backgroundColor: _rose600),
                                        );
                                      }
                                    } finally {
                                      if (mounted) _updateState(() => _busyActionIds.remove('sub:$id'));
                                    }
                                  }
                                },
                        ),
                      ],
                    );

                    if (constraints.maxWidth < 600) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              iconBox,
                              const SizedBox(width: 12),
                              Expanded(child: infoColumn),
                            ],
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              alignment: WrapAlignment.spaceBetween,
                              children: [scoreBadge, actionsRow],
                            ),
                          ),
                        ],
                      );
                    }

                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        iconBox,
                        const SizedBox(width: 12),
                        Expanded(child: infoColumn),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            scoreBadge,
                            const SizedBox(height: 8),
                            actionsRow,
                          ],
                        ),
                      ],
                    );
                  },
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _detailStatTile(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AtkPalette.canvas,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AtkPalette.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: AtkPalette.muted,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: _adminPrimary,
            ),
          ),
        ],
      ),
    );
  }

  void _openViewResponsesModal(Map<String, dynamic> sub) {
    final resolvedList = (sub['questionAnswers'] as List<dynamic>?)
            ?.whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList() ??
        const <Map<String, dynamic>>[];
    final rawAnswers = (sub['answers'] as Map<String, dynamic>?) ?? {};
    final qaItems = resolvedList.isNotEmpty
        ? resolvedList
        : rawAnswers.entries
            .where((e) => e.key != '_triage')
            .map((e) => <String, dynamic>{
                  'question': e.key,
                  'answer': '${e.value}',
                })
            .toList();
    final patientName = (sub['patientName'] ?? sub['email'] ?? 'Participant').toString();
    var pincode = (sub['postcode'] ?? '').toString().trim();
    if (pincode.isEmpty) {
      final subUserId = (sub['userId'] ?? '').toString();
      final subEmail = (sub['email'] ?? sub['patientEmail'] ?? '').toString().toLowerCase();
      for (final pat in _patients) {
        if (pat is! Map) continue;
        final patId = (pat['userId'] ?? pat['id'] ?? '').toString();
        final patEmail = (pat['email'] ?? '').toString().toLowerCase();
        if ((subUserId.isNotEmpty && patId == subUserId) ||
            (subEmail.isNotEmpty && patEmail == subEmail)) {
          final pin = (pat['postcode'] ?? '').toString().trim();
          if (pin.isNotEmpty) {
            pincode = pin;
            break;
          }
        }
      }
    }
    if (pincode.isEmpty) pincode = 'N/A';
    final stage = (sub['type'] ?? sub['stage'] ?? sub['surveyType'] ?? 'INITIAL').toString();
    final score = sub['score'] ?? 0;
    final isCritical =
        sub['isCriticalRisk'] == true ||
        (score is num && score >= _riskThreshold);

    showSelectableDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        elevation: 20,
        backgroundColor: Colors.white,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620, maxHeight: 700),
          child: Padding(
            padding: const EdgeInsets.all(26),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Modal Header
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: isCritical
                              ? [_rose600, const Color(0xFFF43F5E)]
                              : [_indigo600, const Color(0xFF6366F1)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: AtkCopyableIcon(
                        isCritical ? LucideIcons.triangleAlert : LucideIcons.clipboardCheck,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'View Details',
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: _adminPrimary),
                          ),
                          Text(
                            '$patientName • $stage (Score: $score)',
                            style: TextStyle(fontSize: 12, color: isCritical ? _rose600 : AtkPalette.muted, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        LucideIcons.copy,
                        size: 19,
                        color: _indigo600,
                      ),
                      tooltip: 'Copy submission details',
                      onPressed: () => _copyInContext(ctx),
                    ),
                    IconButton(
                      icon: const AtkCopyableIcon(LucideIcons.x, color: Color(0xFF94A3B8)),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    _detailStatTile('NAME', patientName),
                    _detailStatTile('PINCODE', pincode),
                    _detailStatTile('STAGE', stage),
                    _detailStatTile('SCORE', '$score pts'),
                  ],
                ),
                const SizedBox(height: 16),
                const Divider(height: 1, color: Color(0xFFF1F5F9)),
                const SizedBox(height: 16),

                // Question & Answers List
                Expanded(
                  child: qaItems.isEmpty
                      ? const Center(
                          child: Text('No recorded responses for this submission.', style: TextStyle(color: Color(0xFF94A3B8))),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          itemCount: qaItems.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, idx) {
                            final item = qaItems[idx];
                            final section = (item['section'] ?? '').toString().trim();
                            final question = (item['question'] ?? 'Question').toString();
                            final answer = (item['answer'] ?? '').toString();
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              decoration: BoxDecoration(
                                color: AtkPalette.canvas,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: AtkPalette.outline),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: _indigo50,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      'Q${idx + 1}',
                                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: _indigo600),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        if (section.isNotEmpty)
                                          Padding(
                                            padding: const EdgeInsets.only(bottom: 2),
                                            child: Text(
                                              section.toUpperCase(),
                                              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AtkPalette.muted),
                                            ),
                                          ),
                                        Text(
                                          question,
                                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          answer,
                                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _indigo600),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AtkPalette.muted,
                      overlayColor: Colors.transparent,
                      side: const BorderSide(color: AtkPalette.fieldOutline),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    ),
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('Close', style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // =========================================================================
  // TAB 2: DOCTORS & CLINICIANS
  // =========================================================================
  Widget _buildDoctorsTab() {
    final filtered = _doctors.where((d) {
      final text = _doctorSearch.toLowerCase();
      final name = (d['fullName'] ?? d['name'] ?? '').toString().toLowerCase();
      final email = (d['email'] ?? '').toString().toLowerCase();
      final spec = (d['specialization'] ?? '').toString().toLowerCase();
      final pin = (d['servicePincode'] ?? '').toString().toLowerCase();
      return text.isEmpty || name.contains(text) || email.contains(text) || spec.contains(text) || pin.contains(text);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _responsiveSectionHeader(
          title: 'CLINICIANS & DOCTORS',
          subtitle: 'MANAGE REGISTERED CLINICAL PRACTITIONERS & GEOGRAPHIC COVERAGE PINCODES',
          trailing: FilledButton(
            onPressed: () => _openAddDoctorDialog(),
            style: FilledButton.styleFrom(backgroundColor: _indigo600, overlayColor: Colors.transparent),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AtkCopyableIcon(LucideIcons.plus, size: 16),
                SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Add Clinician',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // 4 Summary Metrics
        Builder(
          builder: (_) {
            final coveredPins = <String>{};
            for (final d in _doctors) {
              final raw = (d['servicePincode'] ?? '').toString();
              for (final p in raw.split(',')) {
                final clean = p.trim().toUpperCase();
                if (clean.isNotEmpty) coveredPins.add(clean);
              }
            }
            final criticalPatientsCount = _patients.where((p) => p['isCriticalRisk'] == true).length;
            return _responsiveKpiGrid(
              children: [
                _buildKpiCard('TOTAL CLINICIANS', '${_doctors.length}', 'REGISTERED PRACTITIONERS', LucideIcons.briefcaseMedical, _indigo600),
                _buildKpiCard('PINCODES COVERED', '${coveredPins.length}', 'ACTIVE DISTRICTS', LucideIcons.map, _emerald600),
                _buildKpiCard('COVERAGE REACH', '${_patients.length} Patients', 'LINKED IN TERRITORY', LucideIcons.usersRound, _indigo600),
                _buildKpiCard('CRITICAL IN TERRITORY', '$criticalPatientsCount Alerts', 'DIRECT CLINICAL ALERTS', LucideIcons.triangleAlert, _rose600),
              ],
            );
          },
        ),
        const SizedBox(height: 14),

        TextField(
          controller: _doctorSearchCtrl,
          decoration: InputDecoration(
            hintText: 'Search by name, email, specialization, or pincode...',
            prefixIcon: const AtkCopyableIcon(LucideIcons.search, size: 18),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
          ),
          onChanged: (v) => _updateState(() => _doctorSearch = v),
        ),
        const SizedBox(height: 14),

        if (filtered.isEmpty)
          Container(
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
            child: const Center(child: Text('No clinicians found.')),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: filtered.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (ctx, i) {
              final doc = filtered[i] as Map<String, dynamic>;
              final rawName = (doc['fullName'] ?? doc['name'] ?? '').toString().trim();
              final displayName = rawName.isNotEmpty ? rawName : (doc['email'] != null ? doc['email'].toString().split('@').first : 'Practitioner');
              final initials = rawName.length >= 2
                  ? rawName.substring(0, 2).toUpperCase()
                  : (rawName.isNotEmpty ? rawName.toUpperCase() : 'DR');
              final rawPins = (doc['servicePincode'] ?? '').toString().trim();
              final pinList = rawPins.isNotEmpty
                  ? rawPins.split(',').map((p) => p.trim()).where((p) => p.isNotEmpty).toList()
                  : <String>['Unassigned'];
              final assignedCount = doc['assignedPatientsCount'] ?? doc['activeAssignedCount'] ?? 0;

              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AtkPalette.outline),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x080F172A),
                      blurRadius: 16,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: LayoutBuilder(
                  builder: (_, constraints) {
                    final avatar = Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [_indigo600, Color(0xFF6366F1)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(
                            color: _indigo600.withValues(alpha: 0.25),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Center(
                        child: Text(
                          initials,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    );

                    final doctorInfo = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                displayName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                  color: _adminPrimary,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            const AtkCopyableIcon(
                              LucideIcons.badgeCheck,
                              size: 16,
                              color: _emerald600,
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            const AtkCopyableIcon(LucideIcons.mail, size: 13, color: Color(0xFF94A3B8)),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                doc['email'] ?? '',
                                style: const TextStyle(fontSize: 12, color: AtkPalette.muted),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    );

                    final docSpecs = parseDoctorSpecializations(
                      doc['specializations'],
                      doc['specialization'] ?? 'Physician',
                    );
                    final specializationBadge = Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: (docSpecs.isNotEmpty ? docSpecs : ['Physician']).map((spec) {
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: _indigo50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: _indigo600.withValues(alpha: 0.15)),
                          ),
                          child: Text(
                            spec,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: _indigo600,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }).toList(),
                    );

                    final pinBadges = pinList.map((pin) {
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: AtkPalette.outline),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const AtkCopyableIcon(LucideIcons.mapPin, size: 11, color: AtkPalette.muted),
                            const SizedBox(width: 3),
                            Text(
                              pin,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF334155),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList();

                    final territoryCount = Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: AtkPalette.canvas,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const AtkCopyableIcon(LucideIcons.usersRound, size: 16, color: AtkPalette.muted),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '$assignedCount Patients',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: _adminPrimary,
                                ),
                              ),
                              const Text(
                                'In Coverage Area',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );

                    final actionButtons = Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Tooltip(
                          message: 'Edit Clinician Profile',
                          child: NoSplashInkWell(
                            onTap: () => _openAddDoctorDialog(doc),
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: AtkPalette.canvas,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: AtkPalette.outline),
                              ),
                              child: const AtkCopyableIcon(LucideIcons.pencil, size: 16, color: AtkPalette.muted),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Tooltip(
                          message: 'Remove Clinician',
                          child: NoSplashInkWell(
                            onTap: _busyActionIds.contains('doc:${doc['id']}')
                                ? null
                                : () async {
                              final id = (doc['id'] ?? '').toString();
                              if (id.isNotEmpty) {
                                final confirmed = await showSelectableDialog<bool>(
                                  context: context,
                                  builder: (c) => AlertDialog(
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                    title: const Text('Remove Clinician?'),
                                    content: Text('Are you sure you want to remove $displayName from the platform? This will unassign any active patients linked to this account.'),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.of(c).pop(false),
                                        child: const Text('Cancel'),
                                      ),
                                      FilledButton(
                                        style: FilledButton.styleFrom(backgroundColor: _rose600, overlayColor: Colors.transparent),
                                        onPressed: () => Navigator.of(c).pop(true),
                                        child: const Text('Remove'),
                                      ),
                                    ],
                                  ),
                                );
                                if (confirmed == true) {
                                  _updateState(() => _busyActionIds.add('doc:$id'));
                                  try {
                                    await AdminService.deleteDoctor(id);
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(content: Text('Clinician removed successfully.')),
                                      );
                                    }
                                    await _loadAllData();
                                  } catch (e) {
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text('Error removing clinician: ${e.toString().replaceFirst('Exception: ', '')}'), backgroundColor: _rose600),
                                      );
                                    }
                                  } finally {
                                    if (mounted) _updateState(() => _busyActionIds.remove('doc:$id'));
                                  }
                                }
                              }
                            },
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: _rose50,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0x33E11D48)),
                              ),
                              child: const AtkCopyableIcon(LucideIcons.trash2, size: 16, color: _rose600),
                            ),
                          ),
                        ),
                      ],
                    );

                    if (constraints.maxWidth < 820) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              avatar,
                              const SizedBox(width: 12),
                              Expanded(child: doctorInfo),
                              const SizedBox(width: 8),
                              actionButtons,
                            ],
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              specializationBadge,
                              ...pinBadges,
                              territoryCount,
                            ],
                          ),
                        ],
                      );
                    }

                    return Row(
                      children: [
                        avatar,
                        const SizedBox(width: 16),
                        Expanded(flex: 3, child: doctorInfo),
                        Expanded(
                          flex: 2,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: specializationBadge,
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: pinBadges,
                          ),
                        ),
                        Expanded(flex: 2, child: territoryCount),
                        actionButtons,
                      ],
                    );
                  },
                ),
              );
            },
          ),
      ],
    );
  }

  Future<void> _openAddDoctorDialog([Map<String, dynamic>? doctor]) async {
    final existingName = (doctor?['fullName'] ?? doctor?['name'] ?? '').toString();
    final nameCtrl = TextEditingController(text: existingName);
    final emailCtrl = TextEditingController(text: (doctor?['email'] ?? '').toString());
    final customSpecCtrl = TextEditingController();
    final initialSpecs = parseDoctorSpecializations(
      doctor?['specializations'],
      doctor?['specialization'] ?? 'General Practitioner',
    );
    List<String> selectedSpecs = initialSpecs.isNotEmpty
        ? List<String>.from(initialSpecs)
        : ['General Practitioner'];
    final pinCtrl = TextEditingController(text: (doctor?['servicePincode'] ?? '').toString());
    final phoneCtrl = TextEditingController(text: (doctor?['phoneNumber'] ?? '').toString());

    await showSelectableDialog<void>(
      context: context,
      builder: (ctx) {
        bool isSubmitting = false;
        String? dialogError;
        return _ControllerScope(
          controllers: [nameCtrl, emailCtrl, customSpecCtrl, pinCtrl, phoneCtrl],
          child: StatefulBuilder(
          builder: (context, setDialogState) {
            return Dialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              elevation: 24,
              backgroundColor: Colors.white,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 540),
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Dialog Header with Icon Badge
                        Row(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [_indigo600, Color(0xFF6366F1)],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: BorderRadius.circular(14),
                                boxShadow: [
                                  BoxShadow(
                                    color: _indigo600.withValues(alpha: 0.3),
                                    blurRadius: 10,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: AtkCopyableIcon(
                                doctor == null ? LucideIcons.userRoundPlus : LucideIcons.filePenLine,
                                color: Colors.white,
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    doctor == null ? 'Register New Clinician' : 'Edit Clinician Profile',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 18,
                                      color: _adminPrimary,
                                      letterSpacing: -0.3,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    doctor == null
                                        ? 'Add a clinical practitioner and map regional coverage pincodes.'
                                        : 'Update credentials, service pincodes, and contact details.',
                                    style: const TextStyle(fontSize: 12, color: AtkPalette.muted),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const AtkCopyableIcon(LucideIcons.x, color: Color(0xFF94A3B8)),
                              onPressed: isSubmitting ? null : () => Navigator.of(ctx).pop(),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        const Divider(height: 1, color: Color(0xFFF1F5F9)),
                        const SizedBox(height: 20),

                        // Error Banner
                        if (dialogError != null) ...[
                          Container(
                            padding: const EdgeInsets.all(12),
                            margin: const EdgeInsets.only(bottom: 16),
                            decoration: BoxDecoration(
                              color: _rose50,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: const Color(0x4DE11D48)),
                            ),
                            child: Row(
                              children: [
                                const AtkCopyableIcon(LucideIcons.circleAlert, size: 18, color: _rose600),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    dialogError!,
                                    style: const TextStyle(color: _rose600, fontSize: 13, fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],

                        // Full Name Input
                        const Text(
                          'Full Name',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF334155)),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: nameCtrl,
                          decoration: InputDecoration(
                            hintText: 'e.g. Umesh Janwar (add Dr. manually if desired)',
                            hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
                            prefixIcon: const AtkCopyableIcon(LucideIcons.idCard, color: _indigo600, size: 20),
                            filled: true,
                            fillColor: AtkPalette.canvas,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: AtkPalette.fieldOutline),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: AtkPalette.fieldOutline),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: _indigo600, width: 2),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Email Address Input
                        const Text(
                          'Email Address',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF334155)),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: emailCtrl,
                          readOnly: doctor != null,
                          decoration: InputDecoration(
                            hintText: 'doctor@hospital.org',
                            hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
                            prefixIcon: const AtkCopyableIcon(LucideIcons.atSign, color: _indigo600, size: 20),
                            filled: true,
                            fillColor: doctor == null ? AtkPalette.canvas : const Color(0xFFF1F5F9),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                            helperText: doctor == null ? null : 'Email cannot be changed after initial registration',
                            helperStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: AtkPalette.fieldOutline),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: AtkPalette.fieldOutline),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: _indigo600, width: 2),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Specializations Multi-Choice Input (Array)
                        const Text(
                          'Specializations (Multi-select)',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF334155)),
                        ),
                        const SizedBox(height: 6),
                        DoctorSpecializationPicker(
                          selected: selectedSpecs,
                          customController: customSpecCtrl,
                          enabled: !isSubmitting,
                          accentColor: _indigo600,
                          onChanged: (next) => setDialogState(() {
                            selectedSpecs = next;
                          }),
                        ),
                        const SizedBox(height: 16),

                        // Service Pincodes Input
                        const Text(
                          'Service Pincodes (Territory Coverage)',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF334155)),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: pinCtrl,
                          decoration: InputDecoration(
                            hintText: 'e.g. 302017, 302018, 302019',
                            hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
                            prefixIcon: const AtkCopyableIcon(LucideIcons.map, color: _indigo600, size: 20),
                            filled: true,
                            fillColor: AtkPalette.canvas,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                            helperText: 'Comma-separated 6-digit PIN codes for automated patient routing',
                            helperStyle: const TextStyle(color: AtkPalette.muted, fontSize: 11),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: AtkPalette.fieldOutline),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: AtkPalette.fieldOutline),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: _indigo600, width: 2),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Phone Number Input
                        const Text(
                          'Phone Number',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF334155)),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: phoneCtrl,
                          keyboardType: TextInputType.phone,
                          decoration: InputDecoration(
                            hintText: 'e.g. 9876543210',
                            hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
                            prefixIcon: const AtkCopyableIcon(LucideIcons.phone, color: _indigo600, size: 20),
                            filled: true,
                            fillColor: AtkPalette.canvas,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: AtkPalette.fieldOutline),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: AtkPalette.fieldOutline),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: _indigo600, width: 2),
                            ),
                          ),
                        ),
                        const SizedBox(height: 28),

                        // Dialog Action Buttons
                        SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            spacing: 12,
                            runSpacing: 8,
                            alignment: WrapAlignment.end,
                            children: [
                              OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AtkPalette.muted,
                                  overlayColor: Colors.transparent,
                                  side: const BorderSide(color: AtkPalette.fieldOutline),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                                ),
                                onPressed: isSubmitting ? null : () => Navigator.of(ctx).pop(),
                                child: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.w600)),
                              ),
                              Container(
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [_indigo600, AtkPalette.brand],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  borderRadius: BorderRadius.circular(12),
                                  boxShadow: [
                                    BoxShadow(
                                      color: _indigo600.withValues(alpha: 0.35),
                                      blurRadius: 10,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.transparent,
                                    foregroundColor: Colors.white,
                                    overlayColor: Colors.transparent,
                                    shadowColor: Colors.transparent,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                                  ),
                                  onPressed: isSubmitting
                                      ? null
                                      : () async {
                                          final fullName = nameCtrl.text.trim();
                                          final email = emailCtrl.text.trim().toLowerCase();
                                          if (fullName.length < 2) {
                                            setDialogState(() => dialogError = 'Please enter a valid full name (at least 2 characters).');
                                            return;
                                          }
                                          if (doctor == null && (!email.contains('@') || !email.contains('.'))) {
                                            setDialogState(() => dialogError = 'Please enter a valid email address.');
                                            return;
                                          }

                                          if (selectedSpecs.isEmpty) {
                                            setDialogState(() => dialogError = 'Please select at least one specialization.');
                                            return;
                                          }

                                          setDialogState(() {
                                            isSubmitting = true;
                                            dialogError = null;
                                          });

                                          final scaffoldMessenger = ScaffoldMessenger.of(context);
                                          final navigator = Navigator.of(ctx);

                                            try {
                                              if (doctor == null) {
                                                await AdminService.createDoctor(
                                                  fullName: fullName,
                                                  email: email,
                                                  specializations: selectedSpecs,
                                                  servicePincode: pinCtrl.text.trim(),
                                                  phoneNumber: phoneCtrl.text.trim(),
                                                );
                                              } else {
                                                final docId = (doctor['id'] ?? doctor['userId'] ?? '').toString();
                                                if (docId.isEmpty) {
                                                  throw Exception('Missing doctor identifier.');
                                                }
                                                await AdminService.updateDoctor(
                                                  docId,
                                                  fullName: fullName,
                                                  specializations: selectedSpecs,
                                                  servicePincode: pinCtrl.text.trim(),
                                                  phoneNumber: phoneCtrl.text.trim(),
                                                );
                                              }
                                              if (ctx.mounted) navigator.pop();
                                              if (mounted) {
                                                scaffoldMessenger.showSnackBar(
                                                  SnackBar(
                                                    content: Text(doctor == null ? 'Clinician added successfully.' : 'Clinician updated successfully.'),
                                                    backgroundColor: _emerald600,
                                                  ),
                                                );
                                                _loadAllData();
                                              }
                                            } catch (e) {
                                              if (ctx.mounted) {
                                                setDialogState(() {
                                                  isSubmitting = false;
                                                  dialogError = e.toString().replaceFirst('Exception: ', '');
                                                });
                                              }
                                            }
                                        },
                                  icon: isSubmitting
                                      ? const LottieLoadingIndicator(size: 20, color: Colors.white)
                                      : const AtkCopyableIcon(LucideIcons.circleCheck, size: 18),
                                  label: Text(
                                    doctor == null ? 'Save Clinician' : 'Update Clinician',
                                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
        );
      },
    );
  }

  // =========================================================================
  // TAB 3: PARTICIPANTS
  // =========================================================================
  Widget _buildPatientsTab() {
    final filtered = _patients.where((p) {
      final text = _patientSearch.toLowerCase();
      final name = (p['fullName'] ?? p['name'] ?? '').toString().toLowerCase();
      final email = (p['email'] ?? '').toString().toLowerCase();
      return text.isEmpty || name.contains(text) || email.contains(text);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('PARTICIPANT DIRECTORY', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: _adminPrimary)),
        const Text('REGISTERED PATIENTS & DEMOGRAPHIC DIRECTORY', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey)),
        const SizedBox(height: 10),

        // Demographic summary pills
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(16)),
              child: Text('Total: ${_patients.length}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: _adminPrimary)),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(color: Colors.blue.shade50, borderRadius: BorderRadius.circular(16)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const AtkCopyableIcon(LucideIcons.mars, size: 14, color: Colors.blue),
                  const SizedBox(width: 4),
                  Text('Male: $_malePatientCount', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.blue)),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(color: Colors.pink.shade50, borderRadius: BorderRadius.circular(16)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const AtkCopyableIcon(LucideIcons.venus, size: 14, color: Colors.pink),
                  const SizedBox(width: 4),
                  Text('Female: $_femalePatientCount', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.pink)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        TextField(
          controller: _patientSearchCtrl,
          decoration: InputDecoration(
            hintText: 'Search by participant name or email...',
            prefixIcon: const AtkCopyableIcon(LucideIcons.search, size: 18),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
          ),
          onChanged: (v) => _updateState(() => _patientSearch = v),
        ),
        const SizedBox(height: 14),

        if (filtered.isEmpty)
          Container(
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
            child: const Center(child: Text('No participants found.')),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: filtered.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (ctx, i) {
              final p = filtered[i] as Map<String, dynamic>;
              final isFemale = p['gender']?.toString().toLowerCase() == 'female';
              final isMale = p['gender']?.toString().toLowerCase() == 'male';

              return Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade200)),
                child: LayoutBuilder(
                  builder: (_, constraints) {
                    final rawPatName = (p['fullName'] ?? p['name'] ?? '').toString().trim();
                    final initialChar = rawPatName.isNotEmpty
                        ? rawPatName[0].toUpperCase()
                        : ((p['email']?.toString().trim().isNotEmpty ?? false)
                            ? p['email'].toString().trim()[0].toUpperCase()
                            : 'U');
                    final rawPin = (p['postcode'] ?? '').toString().trim();
                    final avatar = CircleAvatar(
                      backgroundColor: isFemale ? Colors.pink.shade50 : isMale ? Colors.blue.shade50 : Colors.grey.shade100,
                      child: Text(
                        initialChar,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: isFemale ? Colors.pink.shade700 : isMale ? Colors.blue.shade700 : _adminPrimary,
                        ),
                      ),
                    );
                    final participantInfo = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(rawPatName.isNotEmpty ? rawPatName : 'Participant', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: _adminPrimary)),
                        Text(p['email'] ?? '', style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                      ],
                    );
                    final metaRow = Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text('PIN: ${rawPin.isNotEmpty ? rawPin : 'N/A'} • ', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: isFemale ? Colors.pink.shade50 : isMale ? Colors.blue.shade50 : Colors.grey.shade100,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (isMale)
                                const AtkCopyableIcon(LucideIcons.mars, size: 12, color: Colors.blue)
                              else if (isFemale)
                                const AtkCopyableIcon(LucideIcons.venus, size: 12, color: Colors.pink),
                              const SizedBox(width: 2),
                              Text(
                                '${p['gender'] ?? 'Not specified'}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: isFemale ? Colors.pink.shade700 : isMale ? Colors.blue.shade700 : Colors.grey.shade700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                    final viewUserBtn = OutlinedButton.icon(
                      icon: const AtkCopyableIcon(LucideIcons.eye, size: 14, color: _indigo600),
                      label: const Text('View User', style: TextStyle(fontSize: 11, color: _indigo600)),
                      onPressed: () => _openPatientDetailsAndHistoryModal(
                        Map<String, dynamic>.from(p),
                      ),
                    );

                    if (constraints.maxWidth < 680) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              avatar,
                              const SizedBox(width: 12),
                              Expanded(child: participantInfo),
                            ],
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: Wrap(
                              spacing: 10,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              alignment: WrapAlignment.spaceBetween,
                              children: [
                                metaRow,
                                viewUserBtn,
                              ],
                            ),
                          ),
                        ],
                      );
                    }

                    return Row(
                      children: [
                        avatar,
                        const SizedBox(width: 12),
                        Expanded(flex: 2, child: participantInfo),
                        Expanded(flex: 2, child: metaRow),
                        viewUserBtn,
                      ],
                    );
                  },
                ),
              );
            },
          ),
      ],
    );
  }

  void _openPatientDetailsAndHistoryModal(Map<String, dynamic> patient) {
    final patId = (patient['userId'] ?? patient['id'] ?? '').toString();
    final patEmail = (patient['email'] ?? '').toString().toLowerCase();
    final patName = (patient['fullName'] ?? patient['name'] ?? 'Participant').toString();

    final embeddedHistory = (patient['assessmentHistory'] as List<dynamic>?)
            ?.whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .where(_isCompletedSubmission)
            .toList() ??
        <Map<String, dynamic>>[];
    final fallbackHistory = _submissions
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .where((s) {
          if (!_isCompletedSubmission(s)) return false;
          final sUserId = (s['userId'] ?? '').toString();
          final sEmail = (s['email'] ?? s['patientEmail'] ?? '').toString().toLowerCase();
          return (patId.isNotEmpty && sUserId == patId) ||
              (patEmail.isNotEmpty && sEmail == patEmail);
        })
        .toList();
    final history = embeddedHistory.isNotEmpty ? embeddedHistory : fallbackHistory;

    final coveringDoctors = (patient['coveringDoctors'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .toList() ??
        const <String>[];

    showSelectableDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        backgroundColor: Colors.white,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 660, maxHeight: 720),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: _indigo50,
                      child: const AtkCopyableIcon(LucideIcons.userRound, color: _indigo600),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            patName,
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: _adminPrimary),
                          ),
                          Text(
                            patEmail.isNotEmpty ? patEmail : 'No email recorded',
                            style: const TextStyle(fontSize: 12, color: AtkPalette.muted),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        LucideIcons.copy,
                        size: 19,
                        color: _indigo600,
                      ),
                      tooltip: 'Copy participant details',
                      onPressed: () => _copyInContext(ctx),
                    ),
                    IconButton(
                      icon: const AtkCopyableIcon(LucideIcons.x, color: Color(0xFF94A3B8)),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    _detailStatTile('NAME', patName),
                    _detailStatTile('PHONE', ((patient['phoneNumber'] ?? '').toString().trim().isNotEmpty ? patient['phoneNumber'].toString() : 'Not set')),
                    _detailStatTile('PINCODE', ((patient['postcode'] ?? '').toString().trim().isNotEmpty ? patient['postcode'].toString() : 'N/A')),
                    _detailStatTile('AGE GROUP', ((patient['ageGroup'] ?? '').toString().trim().isNotEmpty ? patient['ageGroup'].toString() : 'N/A')),
                    _detailStatTile('GENDER', (patient['gender'] ?? 'Not specified').toString()),
                    _detailStatTile('OCCUPATION', ((patient['occupation'] ?? '').toString().trim().isNotEmpty ? patient['occupation'].toString() : 'N/A')),
                    _detailStatTile('MARITAL STATUS', ((patient['maritalStatus'] ?? '').toString().trim().isNotEmpty ? patient['maritalStatus'].toString() : 'N/A')),
                    _detailStatTile('HIGHEST SCORE', '${patient['maxScore'] ?? 0} pts'),
                    _detailStatTile('COMPLETED ASSESSMENTS', '${history.length}'),
                    if (coveringDoctors.isNotEmpty)
                      _detailStatTile('ASSIGNED CLINICIANS', coveringDoctors.join(', ')),
                  ],
                ),
                const SizedBox(height: 18),
                const Divider(height: 1, color: AtkPalette.outline),
                const SizedBox(height: 14),
                Text(
                  'Assessment History (${history.length})',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: _adminPrimary),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: history.isEmpty
                      ? const Center(
                          child: Text(
                            'No completed assessments recorded for this user yet.',
                            style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                          ),
                        )
                      : ListView.separated(
                          itemCount: history.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (_, idx) {
                            final item = history[idx];
                            final stage = (item['type'] ?? 'INITIAL').toString();
                            final score = (item['score'] as num?)?.toInt() ?? 0;
                            final isCrit = score >= _criticalThreshold;
                            final isMod = !isCrit && score >= _riskThreshold;
                            final ts = (item['completedAt'] ?? item['createdAt'] ?? '').toString();
                            return Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AtkPalette.canvas,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isCrit ? _rose600.withValues(alpha: 0.35) : AtkPalette.outline,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '$stage • Score: $score pts (${isCrit ? 'CRITICAL' : (isMod ? 'MODERATE' : 'MILD')})',
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: isCrit ? _rose600 : _adminPrimary,
                                          ),
                                        ),
                                        if (ts.isNotEmpty)
                                          Text(
                                            'Completed: $ts',
                                            style: const TextStyle(fontSize: 11, color: AtkPalette.muted),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  FilledButton.tonal(
                                    onPressed: () => _openViewResponsesModal({
                                      ...item,
                                      'patientName': patName,
                                      'email': patient['email'],
                                      'postcode': patient['postcode'],
                                    }),
                                    child: const Text('View Q&A', style: TextStyle(fontSize: 12)),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton(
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

  // =========================================================================
  // TAB 4: CLINICAL ANALYTICS & TRENDS (EZY-ZIP MATCH)
  // =========================================================================
  Widget _buildAnalyticsTab() {
    final completedSubs = _analytics['totalCompletedSubmissions'] ?? _submissions.length;
    final criticalAlerts = _analytics['criticalAlertsCount'] ?? 0;
    final criticalRate = completedSubs > 0 ? ((criticalAlerts / completedSubs) * 100).round() : 0;
    final topPincodes = (_analytics['topPincodes'] as List<dynamic>?) ?? [];
    final funnel = (_analytics['funnel'] as List<dynamic>?) ?? [];
    final riskDist = (_analytics['riskDistribution'] as List<dynamic>?) ?? [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _responsiveSectionHeader(
          title: 'CLINICAL ANALYTICS & TRENDS',
          subtitle: 'COHORT DROP-OFF FUNNEL, RISK SEVERITY BREAKDOWNS & GEOGRAPHIC HOTSPOTS',
          trailing: FilledButton.icon(
            onPressed: _exportAnalyticsCsv,
            icon: const AtkCopyableIcon(LucideIcons.download, size: 16),
            label: const Text('Export CSV'),
            style: FilledButton.styleFrom(backgroundColor: _indigo600, overlayColor: Colors.transparent),
          ),
        ),
        const SizedBox(height: 16),

        // 4 KPI Summary Cards
        Builder(
          builder: (_) {
            final topPin = topPincodes.isNotEmpty
                ? (topPincodes.first['pincode'] ?? 'None').toString()
                : (_analytics['topRiskArea']?.toString() ?? 'None');
            final topCriticalCount = topPincodes.isNotEmpty
                ? (topPincodes.first['criticalCount'] as num?)?.toInt() ?? 0
                : (_analytics['topRiskAreaCount'] as num?)?.toInt() ?? 0;
            final topTotalCount = topPincodes.isNotEmpty
                ? (topPincodes.first['totalSubmissions'] as num?)?.toInt() ?? 0
                : (_analytics['topRiskAreaTotal'] as num?)?.toInt() ?? 0;
            return _responsiveKpiGrid(
              children: [
                _buildKpiCard('COMPLETED ASSESSMENTS', '$completedSubs', 'STAGE 2 & STAGE 3', LucideIcons.circleCheck, _indigo600),
                _buildKpiCard(
                  'CRITICAL SEVERITY ALERTS',
                  '$criticalAlerts',
                  'SCORE >= $_criticalThreshold • TAP TO SET THRESHOLD',
                  LucideIcons.triangleAlert,
                  _rose600,
                  onTap: () => _openEditThresholdDialog('criticalValue', _criticalThreshold),
                ),
                _buildKpiCard('OVERALL CRITICAL RATE', '$criticalRate%', 'COHORT RATIO', LucideIcons.chartPie, _amber600),
                _buildKpiCard(
                  'TOP RISK AREA',
                  topPin != 'None' && topCriticalCount > 0 ? '$topPin ($topCriticalCount)' : topPin,
                  topPin != 'None'
                      ? '$topCriticalCount CRITICAL • $topTotalCount TOTAL'
                      : 'HIGHEST CRITICAL DENSITY',
                  LucideIcons.mapPin,
                  _rose600,
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 20),

        // Funnel & Risk Distribution Row
        _responsivePanels(
          breakpoint: 900,
          gap: 14,
          flexes: const [7, 5],
          children: [
            // 6-Stage Progression Funnel
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade200)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('CLINICAL PROGRESSION FUNNEL', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: _adminPrimary)),
                            Text('Drop-off from user onboarding through stage 3 critical triage', style: TextStyle(fontSize: 10, color: Colors.grey)),
                          ],
                        ),
                      ),
                      SizedBox(width: 8),
                      Text('6 Stages', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: _indigo600)),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (funnel.isEmpty)
                    _buildDefaultFunnel()
                  else
                    ...funnel.asMap().entries.map((entry) {
                      final idx = entry.key + 1;
                      final step = entry.value as Map<String, dynamic>;
                      final rawStage = (step['stage'] ?? '').toString().trim();
                      final stage = rawStage.replaceFirst(RegExp(r'^\d+\.\s*'), '');
                      final count = step['count'] ?? 0;
                      final pct = (step['pct'] as num?)?.toInt() ?? 0;
                      final isLast = idx == funnel.length;

                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    '$idx. $stage',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: _adminPrimary),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text('$count ($pct%)', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey)),
                              ],
                            ),
                            const SizedBox(height: 4),
                            LottieLinearProgressBar(
                              value: pct / 100.0,
                              backgroundColor: Colors.grey.shade100,
                              color: isLast ? _rose600 : _indigo600,
                              height: 8,
                            ),
                          ],
                        ),
                      );
                    }),
                ],
              ),
            ),

            // Severity Distribution
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade200)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('SEVERITY DISTRIBUTION', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: _adminPrimary)),
                  const Text('Stratified participant assessment scores', style: TextStyle(fontSize: 10, color: Colors.grey)),
                  const SizedBox(height: 16),

                  _buildRiskCard('Mild / Low Risk', riskDist.isNotEmpty ? '${riskDist[0]['count'] ?? 0}' : '0', _emerald600, _emerald50),
                  const SizedBox(height: 10),
                  _buildRiskCard('Moderate / At-Risk', riskDist.length > 1 ? '${riskDist[1]['count'] ?? 0}' : '0', _amber600, _amber50),
                  const SizedBox(height: 10),
                  _buildRiskCard('Critical / Severe (Alerted)', riskDist.length > 2 ? '${riskDist[2]['count'] ?? 0}' : '$criticalAlerts', _rose600, _rose50),

                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text('Auto-escalation on Critical Severity', style: TextStyle(fontSize: 10, color: Colors.grey)),
                      ),
                      const SizedBox(width: 8),
                      Text('$criticalAlerts active cases', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: _rose600)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),

        // Geographic Hotspots
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade200)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('GEOGRAPHIC HOTSPOT MAPPING', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: _adminPrimary)),
              const Text('Identifies high-density areas of critical clinical need by postal code', style: TextStyle(fontSize: 10, color: Colors.grey)),
              const SizedBox(height: 12),
              if (topPincodes.isEmpty)
                _buildDefaultPincodes()
              else
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: topPincodes.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (ctx, i) {
                    final pin = topPincodes[i] as Map<String, dynamic>;
                    final rate = (pin['criticalRate'] as num?)?.toInt() ?? 0;

                    return _buildResponsiveHotspotRow(
                      pincode: (pin['pincode'] ?? 'Unknown').toString(),
                      statusLabel: rate > 30 ? 'HIGH RISK' : 'STABLE',
                      isHighRisk: rate > 30,
                      details: [
                        Text('Assessments: ${pin['totalSubmissions'] ?? 0}', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                        Text('Critical: ${pin['criticalCount'] ?? 0}', style: const TextStyle(fontSize: 11, color: _rose600, fontWeight: FontWeight.bold)),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 80,
                              child: LottieLinearProgressBar(
                                value: rate / 100.0,
                                backgroundColor: Colors.grey.shade100,
                                color: rate > 30 ? _rose600 : _emerald600,
                                height: 6,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text('$rate%', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey)),
                          ],
                        ),
                      ],
                    );
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRiskCard(String label, String count, Color color, Color bg) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Row(
              children: [
                AtkCopyableIcon(LucideIcons.circle, color: color, size: 10),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: color),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(count, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: color)),
        ],
      ),
    );
  }

  Widget _buildDefaultFunnel() {
    final totalReg = _patients.length;
    final profileDone = (_stats['profileCompleted'] as num?)?.toInt() ?? 0;
    final initialDone = (_stats['initialSurveyCompleted'] as num?)?.toInt() ?? 0;
    final detailedDone = (_stats['detailedSurveyCompleted'] as num?)?.toInt() ?? 0;
    int pctOf(int n) => totalReg > 0 ? math.min(100, ((n / totalReg) * 100).round()) : 0;

    final steps = [
      {'stage': '1. Registered Users', 'count': totalReg, 'pct': totalReg > 0 ? 100 : 0},
      {'stage': '2. Profile Completed', 'count': profileDone, 'pct': pctOf(profileDone)},
      {'stage': '3. Initial Screening (Stg 2)', 'count': initialDone, 'pct': pctOf(initialDone)},
      {'stage': '4. Stage 3 Unlocked', 'count': detailedDone, 'pct': pctOf(detailedDone)},
      {'stage': '5. Detailed Assessment Done', 'count': 0, 'pct': 0},
      {'stage': '6. Critical Risk Alerts', 'count': 0, 'pct': 0},
    ];

    return Column(
      children: steps.map((s) {
        final pct = s['pct'] as int;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      s['stage'] as String,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: _adminPrimary),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text('${s['count']} ($pct%)', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey)),
                ],
              ),
              const SizedBox(height: 4),
              LottieLinearProgressBar(
                value: pct / 100.0,
                backgroundColor: Colors.grey.shade100,
                color: _indigo600,
                height: 8,
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildDefaultPincodes() {
    return Container(
      padding: const EdgeInsets.all(24),
      alignment: Alignment.center,
      child: Text(
        'No hotspot submissions recorded for this category yet.',
        style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
      ),
    );
  }

  /// Renders a geographic hotspot row horizontally on wide screens and wrapped on narrow widths.
  Widget _buildResponsiveHotspotRow({
    required String pincode,
    required List<Widget> details,
    required String statusLabel,
    required bool isHighRisk,
  }) {
    final pinBadge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(4)),
      child: Text(pincode, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: _adminPrimary)),
    );
    final statusBadge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: isHighRisk ? _rose50 : _emerald50, borderRadius: BorderRadius.circular(6)),
      child: Text(statusLabel, style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: isHighRisk ? _rose600 : _emerald600)),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: LayoutBuilder(
        builder: (_, constraints) {
          if (constraints.maxWidth < 560) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [pinBadge, statusBadge],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: details,
                ),
              ],
            );
          }

          return Row(
            children: [
              pinBadge,
              const SizedBox(width: 14),
              ...details.map((w) => Expanded(child: w)),
              statusBadge,
            ],
          );
        },
      ),
    );
  }

  // =========================================================================
  // TAB 5: SURVEY EDITOR & PROTOCOL LOGIC (EZY-ZIP MATCH)
  // =========================================================================
  Widget _buildSurveyEditorTab() {
    final settings = (_surveyEditor['settings'] as Map<String, dynamic>?) ?? {};
    final sections = (_surveyEditor['sections'] as List<dynamic>?) ?? [];
    final activeSection = sections.firstWhere(
      (s) => _sectionKey(s) == _selectedSectionKey,
      orElse: () => sections.isNotEmpty ? sections.first : <String, dynamic>{},
    );
    final questions = (activeSection['questions'] as List<dynamic>?) ?? [];
    final filteredQs = questions.where((q) {
      final t = _questionSearch.toLowerCase();
      final text = (q['text'] ?? '').toString().toLowerCase();
      return t.isEmpty || text.contains(t);
    }).toList();

    final threshold = (settings['threshold'] as num?)?.toInt() ?? 30;
    final criticalVal = (settings['criticalValue'] as num?)?.toInt() ?? 50;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _responsiveSectionHeader(
          title: 'SURVEY EDITOR & PROTOCOL LOGIC',
          subtitle: 'CONFIGURABLE SCORING THRESHOLDS, SECTIONS, QUESTION BANK & DISPLAY LOGIC',
          trailing: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _buildEditorCategoryPill('Addiction Path', 'ADDICTION'),
              _buildEditorCategoryPill('Mental Health Path', 'MENTAL'),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Threshold Cards Row
        _responsivePanels(
          breakpoint: 760,
          gap: 12,
          children: [
            _buildThresholdCard('STAGE 3 UNLOCK', '$threshold', 'Min score required to unlock Stage 3 detailed modules', LucideIcons.lockOpen, _indigo600, () => _openEditThresholdDialog('threshold', threshold)),
            _buildThresholdCard('CRITICAL VALUE', '$criticalVal', 'Score threshold for highlighting critical severity risk', LucideIcons.bellRing, _rose600, () => _openEditThresholdDialog('criticalValue', criticalVal)),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade200)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('NOTIFICATION TEMPLATE', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Colors.grey)),
                  const SizedBox(height: 6),
                  const Text('Follow-Up Email', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: _adminPrimary)),
                  const SizedBox(height: 6),
                  OutlinedButton.icon(
                    onPressed: _openEditEmailTemplateDialog,
                    icon: const AtkCopyableIcon(LucideIcons.filePenLine, size: 14),
                    label: const Text('Edit Template', style: TextStyle(fontSize: 11)),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),

        // 2-Column: Left Sections List, Right Question Bank
        _responsivePanels(
          breakpoint: 860,
          gap: 14,
          flexes: const [4, 8],
          children: [
            // Left Column: Sections
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade200)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('SECTIONS', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: _adminPrimary)),
                  const SizedBox(height: 10),
                  if (sections.isEmpty)
                    const Text('No sections configured', style: TextStyle(fontSize: 11, color: Colors.grey))
                  else
                    ...sections.map((sec) {
                      final key = _sectionKey(sec);
                      final isSelected = key.isNotEmpty && key == _selectedSectionKey;
                      final secTitle = (sec['name'] ?? sec['title'] ?? 'Section').toString();
                      final secStage = (sec['stage'] ?? 'STAGE 2').toString();
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: NoSplashInkWell(
                          onTap: () => _updateState(() => _selectedSectionKey = key),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: isSelected ? _indigo50 : Colors.grey.shade50,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: isSelected ? _indigo600 : Colors.grey.shade200),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    secTitle,
                                    style: TextStyle(fontWeight: isSelected ? FontWeight.bold : FontWeight.w600, fontSize: 12, color: isSelected ? _indigo600 : _adminPrimary),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4)),
                                  child: Text(secStage, style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Colors.grey.shade700)),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                ],
              ),
            ),

            // Right Column: Question Bank
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade200)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text((activeSection['name'] ?? activeSection['title'] ?? 'Question Bank').toString(), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: _adminPrimary)),
                        FilledButton.icon(
                          onPressed: () => _openAddQuestionDialog((activeSection['name'] ?? activeSection['title'])?.toString()),
                          icon: const AtkCopyableIcon(LucideIcons.plus, size: 14),
                          label: const Text('Add Question', style: TextStyle(fontSize: 11)),
                          style: FilledButton.styleFrom(backgroundColor: _indigo600, overlayColor: Colors.transparent, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  TextField(
                    controller: _questionSearchCtrl,
                    decoration: InputDecoration(
                      hintText: 'Filter questions...',
                      prefixIcon: const AtkCopyableIcon(LucideIcons.search, size: 16),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onChanged: (v) => _updateState(() => _questionSearch = v),
                  ),
                  const SizedBox(height: 12),

                  if (filteredQs.isEmpty)
                    const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('No questions found in this section.')))
                  else
                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: filteredQs.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (ctx, i) {
                        final q = filteredQs[i] as Map<String, dynamic>;
                        final type = q['kind'] ?? q['type'] ?? 'CHOICE';
                        return Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: Colors.grey.shade50, borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.grey.shade200)),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const AtkCopyableIcon(LucideIcons.gripVertical, color: Colors.grey, size: 18),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(color: _indigo50, borderRadius: BorderRadius.circular(4)),
                                      child: Text(type.toString().toUpperCase(), style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: _indigo600)),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(q['text'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: _adminPrimary)),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Delete question',
                                style: IconButton.styleFrom(
                                  overlayColor: Colors.transparent,
                                ),
                                icon: const AtkCopyableIcon(
                                  LucideIcons.trash2,
                                  size: 18,
                                  color: _rose600,
                                ),
                                onPressed: () => _confirmDeleteQuestion(
                                  q,
                                  activeSection['name']?.toString(),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildEditorCategoryPill(String title, String cat) {
    final active = _surveyEditorCategory == cat;
    return NoSplashInkWell(
      onTap: () {
        _updateState(() => _surveyEditorCategory = cat);
        _loadSurveyEditor();
      },
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: active ? _adminPrimary : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(title, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: active ? Colors.white : Colors.grey.shade700)),
      ),
    );
  }

  Widget _buildThresholdCard(String title, String val, String subtitle, IconData icon, Color color, VoidCallback onEdit) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade200)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Colors.grey)),
              IconButton(icon: const AtkCopyableIcon(LucideIcons.pencil, size: 14, color: Colors.grey), onPressed: onEdit),
            ],
          ),
          Text(val, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: color)),
          Text(subtitle, style: TextStyle(fontSize: 10, color: Colors.grey.shade600)),
        ],
      ),
    );
  }

  Future<void> _openEditThresholdDialog(
    String key,
    int currentVal, {
    bool editBoth = false,
  }) async {
    final initialUnlock = editBoth ? _riskThreshold : currentVal;
    final initialCritical = _criticalThreshold;
    await showSelectableDialog<void>(
      context: context,
      builder: (_) => _ThresholdEditDialog(
        settingKey: key,
        initialUnlock: initialUnlock,
        initialCritical: initialCritical,
        editBoth: editBoth,
        onSave: (payload) async {
          await AdminService.saveSurveySettings(payload);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Threshold setting updated successfully.'),
              ),
            );
          }
          await _loadAllData();
        },
      ),
    );
  }

  Future<void> _openEditEmailTemplateDialog() async {
    final settings = (_surveyEditor['settings'] as Map<String, dynamic>?) ?? {};
    final emailTmpl = (settings['followUpEmail'] as Map<String, dynamic>?) ??
        (settings['emailTemplate'] as Map<String, dynamic>?) ??
        {};
    final subjCtrl = TextEditingController(
      text: (emailTmpl['subject'] ?? 'Novtek ATK - Your Assessment Summary & Next Steps').toString(),
    );
    final bodyCtrl = TextEditingController(
      text: (emailTmpl['body'] ?? emailTmpl['bodyHtml'] ?? 'Please reach out to our clinical care coordinator.').toString(),
    );

    await showSelectableDialog<void>(
      context: context,
      builder: (ctx) {
        bool isSubmitting = false;
        String? dialogError;
        return _ControllerScope(
          controllers: [subjCtrl, bodyCtrl],
          child: StatefulBuilder(
          builder: (ctx, setDialogState) => Dialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            backgroundColor: Colors.white,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [_indigo600, Color(0xFF6366F1)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const AtkCopyableIcon(LucideIcons.mailCheck, color: Colors.white, size: 20),
                        ),
                        const SizedBox(width: 14),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Follow-Up Email Template', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: _adminPrimary)),
                              Text('Dispatched automatically when severe critical scores are flagged', style: TextStyle(fontSize: 11, color: AtkPalette.muted)),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const AtkCopyableIcon(LucideIcons.x, color: Color(0xFF94A3B8)),
                          onPressed: isSubmitting ? null : () => Navigator.of(ctx).pop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    const Text('Email Subject', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF334155))),
                    const SizedBox(height: 6),
                    TextField(
                      controller: subjCtrl,
                      enabled: !isSubmitting,
                      decoration: InputDecoration(
                        prefixIcon: const AtkCopyableIcon(LucideIcons.type, color: _indigo600, size: 20),
                        filled: true,
                        fillColor: AtkPalette.canvas,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AtkPalette.fieldOutline)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AtkPalette.fieldOutline)),
                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _indigo600, width: 2)),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text('Body Template (HTML or Plain Text)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF334155))),
                    const SizedBox(height: 6),
                    TextField(
                      controller: bodyCtrl,
                      enabled: !isSubmitting,
                      maxLines: 6,
                      decoration: InputDecoration(
                        errorText: dialogError,
                        filled: true,
                        fillColor: AtkPalette.canvas,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AtkPalette.fieldOutline)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AtkPalette.fieldOutline)),
                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _indigo600, width: 2)),
                      ),
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        alignment: WrapAlignment.end,
                        children: [
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AtkPalette.muted,
                              overlayColor: Colors.transparent,
                              side: const BorderSide(color: AtkPalette.fieldOutline),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                            ),
                            onPressed: isSubmitting ? null : () => Navigator.of(ctx).pop(),
                            child: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.w600)),
                          ),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: _indigo600,
                              overlayColor: Colors.transparent,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                            ),
                            onPressed: isSubmitting
                                ? null
                                : () async {
                                    final subj = subjCtrl.text.trim();
                                    final body = bodyCtrl.text.trim();
                                    if (subj.isEmpty || body.isEmpty) {
                                      setDialogState(() => dialogError = 'Subject and body cannot be empty.');
                                      return;
                                    }
                                    setDialogState(() {
                                      isSubmitting = true;
                                      dialogError = null;
                                    });
                                    try {
                                      await AdminService.saveSurveySettings({
                                        'emailSubject': subj,
                                        'emailBody': body,
                                      });
                                      if (ctx.mounted) Navigator.of(ctx).pop();
                                      if (mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(content: Text('Follow-up email template saved successfully.')),
                                        );
                                      }
                                      _loadSurveyEditor();
                                    } catch (e) {
                                      if (ctx.mounted) {
                                        setDialogState(() {
                                          isSubmitting = false;
                                          dialogError = e.toString().replaceFirst('Exception: ', '');
                                        });
                                      }
                                    }
                                  },
                            child: isSubmitting
                                ? const LottieLoadingIndicator(size: 18, color: Colors.white)
                                : const Text('Save Template', style: TextStyle(fontWeight: FontWeight.w700)),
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
        );
      },
    );
  }

  Future<void> _confirmDeleteQuestion(
    Map<String, dynamic> question,
    String? sectionName,
  ) async {
    final text = (question['text'] ?? 'this question').toString();
    final confirmed = await showSelectableDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'Delete question',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Text(
          'Delete "$text" from ${sectionName ?? 'this section'}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: _rose600,
              overlayColor: Colors.transparent,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await AdminService.deleteQuestion(
        surveyType: _surveyEditorCategory == 'MENTAL' ? 'MENTAL' : 'INITIAL',
        questionId: (question['questionId'] ?? question['id'] ?? '').toString(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Question deleted successfully.')),
      );
      await _loadSurveyEditor();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Failed to delete question: ${e.toString().replaceFirst('Exception: ', '')}',
          ),
          backgroundColor: _rose600,
        ),
      );
    }
  }

  Future<void> _openAddQuestionDialog(String? sectionName) async {
    final textCtrl = TextEditingController();
    await showSelectableDialog<void>(
      context: context,
      builder: (ctx) {
        bool isSubmitting = false;
        String? dialogError;
        return _ControllerScope(
          controllers: [textCtrl],
          child: StatefulBuilder(
          builder: (ctx, setDialogState) => Dialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            backgroundColor: Colors.white,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [_indigo600, Color(0xFF6366F1)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const AtkCopyableIcon(LucideIcons.circleHelp, color: Colors.white, size: 20),
                        ),
                        const SizedBox(width: 14),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Add Question to Section', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: _adminPrimary)),
                              Text('Configure item prompt and clinical telemetry', style: TextStyle(fontSize: 11, color: AtkPalette.muted)),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const AtkCopyableIcon(LucideIcons.x, color: Color(0xFF94A3B8)),
                          onPressed: isSubmitting ? null : () => Navigator.of(ctx).pop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    const Text('Question Text', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF334155))),
                    const SizedBox(height: 6),
                    TextField(
                      controller: textCtrl,
                      enabled: !isSubmitting,
                      decoration: InputDecoration(
                        hintText: 'e.g. How often do you experience withdrawal symptoms?',
                        errorText: dialogError,
                        filled: true,
                        fillColor: AtkPalette.canvas,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AtkPalette.fieldOutline)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AtkPalette.fieldOutline)),
                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _indigo600, width: 2)),
                      ),
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        alignment: WrapAlignment.end,
                        children: [
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AtkPalette.muted,
                              overlayColor: Colors.transparent,
                              side: const BorderSide(color: AtkPalette.fieldOutline),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                            ),
                            onPressed: isSubmitting ? null : () => Navigator.of(ctx).pop(),
                            child: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.w600)),
                          ),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: _indigo600,
                              overlayColor: Colors.transparent,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                            ),
                            onPressed: isSubmitting
                                ? null
                                : () async {
                                    final prompt = textCtrl.text.trim();
                                    if (prompt.length < 2) {
                                      setDialogState(() => dialogError = 'Enter question text (at least 2 characters).');
                                      return;
                                    }
                                    setDialogState(() {
                                      isSubmitting = true;
                                      dialogError = null;
                                    });
                                    try {
                                      await AdminService.saveQuestion({
                                        'surveyType': _surveyEditorCategory == 'MENTAL' ? 'MENTAL' : 'INITIAL',
                                        'section': sectionName ?? 'Risk Assessment & Screening',
                                        'text': prompt,
                                        'kind': 'choice',
                                      });
                                      if (ctx.mounted) Navigator.of(ctx).pop();
                                      if (mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(content: Text('Question added successfully.')),
                                        );
                                        _loadSurveyEditor();
                                      }
                                    } catch (e) {
                                      if (ctx.mounted) {
                                        setDialogState(() {
                                          isSubmitting = false;
                                          dialogError = e.toString().replaceFirst('Exception: ', '');
                                        });
                                      }
                                    }
                                  },
                            child: isSubmitting
                                ? const LottieLoadingIndicator(size: 18, color: Colors.white)
                                : const Text('Add Question', style: TextStyle(fontWeight: FontWeight.w700)),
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
        );
      },
    );
  }

  // =========================================================================
  // TAB 6: SYSTEM AUDIT & SECURITY LOGS
  // =========================================================================
  Widget _buildLogsTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _responsiveSectionHeader(
          title: 'SYSTEM AUDIT & SECURITY LOGS',
          subtitle: 'IMMUTABLE AUDIT TRAIL, SECURITY EVENTS & ADMINISTRATIVE ACTIONS',
          trailing: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: _exportLogsCsv,
                icon: const AtkCopyableIcon(LucideIcons.download, size: 16),
                label: const Text('Export CSV'),
                style: FilledButton.styleFrom(backgroundColor: _indigo600, overlayColor: Colors.transparent),
              ),
              OutlinedButton.icon(
                onPressed: _purgeLogs,
                icon: const AtkCopyableIcon(LucideIcons.brushCleaning, size: 16, color: _rose600),
                label: const Text('Purge Logs', style: TextStyle(color: _rose600)),
                style: OutlinedButton.styleFrom(side: const BorderSide(color: _rose600), overlayColor: Colors.transparent),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        if (_logs.isEmpty)
          Container(
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
            child: const Center(child: Text('No audit logs recorded for this selection.')),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _logs.length,
            separatorBuilder: (_, _) => const SizedBox(height: 6),
            itemBuilder: (ctx, i) {
              final log = _logs[i] as Map<String, dynamic>;
              final action = (log['action'] ?? 'EVENT').toString();
              final timestampText = Text(log['createdAt'] ?? '', style: const TextStyle(fontSize: 11, color: Colors.grey));
              final actionBadge = Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: _indigo50, borderRadius: BorderRadius.circular(4)),
                child: Text(action, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: _indigo600)),
              );
              final detailsText = Text(log['details'] ?? log['message'] ?? 'Action performed', style: const TextStyle(fontSize: 11, color: _adminPrimary));

              return Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.grey.shade200)),
                child: LayoutBuilder(
                  builder: (_, constraints) {
                    if (constraints.maxWidth < 640) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [timestampText, actionBadge],
                          ),
                          const SizedBox(height: 6),
                          detailsText,
                        ],
                      );
                    }

                    return Row(
                      children: [
                        timestampText,
                        const SizedBox(width: 14),
                        actionBadge,
                        const SizedBox(width: 14),
                        Expanded(child: detailsText),
                      ],
                    );
                  },
                ),
              );
            },
          ),
      ],
    );
  }
}

class _ControllerScope extends StatefulWidget {
  const _ControllerScope({
    required this.controllers,
    required this.child,
  });

  final List<ChangeNotifier> controllers;
  final Widget child;

  @override
  State<_ControllerScope> createState() => _ControllerScopeState();
}

class _ControllerScopeState extends State<_ControllerScope> {
  @override
  void dispose() {
    for (final controller in widget.controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _ThresholdEditDialog extends StatefulWidget {
  const _ThresholdEditDialog({
    required this.settingKey,
    required this.initialUnlock,
    required this.initialCritical,
    required this.editBoth,
    required this.onSave,
  });

  final String settingKey;
  final int initialUnlock;
  final int initialCritical;
  final bool editBoth;
  final Future<void> Function(Map<String, dynamic> payload) onSave;

  @override
  State<_ThresholdEditDialog> createState() => _ThresholdEditDialogState();
}

class _ThresholdEditDialogState extends State<_ThresholdEditDialog> {
  late final TextEditingController _unlockCtrl;
  late final TextEditingController _criticalCtrl;
  final ValueNotifier<({bool isSubmitting, String? error})> _status =
      ValueNotifier((isSubmitting: false, error: null));

  @override
  void initState() {
    super.initState();
    _unlockCtrl = TextEditingController(text: '${widget.initialUnlock}');
    _criticalCtrl = TextEditingController(text: '${widget.initialCritical}');
  }

  @override
  void dispose() {
    _unlockCtrl.dispose();
    _criticalCtrl.dispose();
    _status.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final Map<String, dynamic> payload;
    if (widget.editBoth) {
      final unlockVal = int.tryParse(_unlockCtrl.text.trim());
      final critVal = int.tryParse(_criticalCtrl.text.trim());
      if (unlockVal == null || unlockVal < 0 || unlockVal > 1000) {
        _status.value = (
          isSubmitting: false,
          error: 'Stage 3 unlock threshold must be 0–1000.',
        );
        return;
      }
      if (critVal == null || critVal < 0 || critVal > 1000) {
        _status.value = (
          isSubmitting: false,
          error: 'Critical value threshold must be 0–1000.',
        );
        return;
      }
      if (critVal < unlockVal) {
        _status.value = (
          isSubmitting: false,
          error: 'Critical value must be >= Stage 3 unlock threshold ($unlockVal).',
        );
        return;
      }
      payload = {'threshold': unlockVal, 'criticalValue': critVal};
    } else {
      final val = int.tryParse(_unlockCtrl.text.trim());
      if (val == null || val < 0 || val > 1000) {
        _status.value = (
          isSubmitting: false,
          error: 'Enter a whole number between 0 and 1000.',
        );
        return;
      }
      payload = {widget.settingKey: val};
    }

    _status.value = (isSubmitting: true, error: null);
    try {
      await widget.onSave(payload);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        _status.value = (
          isSubmitting: false,
          error: e.toString().replaceFirst('Exception: ', ''),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isCritical = !widget.editBoth && widget.settingKey == 'criticalValue';
    return ValueListenableBuilder<({bool isSubmitting, String? error})>(
      valueListenable: _status,
      builder: (context, status, _) {
        return Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          backgroundColor: Colors.white,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: isCritical
                                ? [_rose600, const Color(0xFFF43F5E)]
                                : [_indigo600, const Color(0xFF6366F1)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: AtkCopyableIcon(
                          isCritical
                              ? LucideIcons.bellRing
                              : LucideIcons.lockOpen,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.editBoth
                                  ? 'Score Thresholds'
                                  : (isCritical
                                        ? 'Critical Value Threshold'
                                        : 'Stage 3 Unlock Threshold'),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                                color: _adminPrimary,
                              ),
                            ),
                            Text(
                              widget.editBoth
                                  ? 'Configure Stage 3 unlock and critical risk cutoffs'
                                  : (isCritical
                                        ? 'Triggers high-priority clinical triage flags'
                                        : 'Required score to unlock in-depth modules'),
                              style: const TextStyle(
                                fontSize: 11,
                                color: AtkPalette.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const AtkCopyableIcon(
                          LucideIcons.x,
                          color: Color(0xFF94A3B8),
                        ),
                        onPressed: status.isSubmitting
                            ? null
                            : () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text(
                    widget.editBoth
                        ? 'Stage 3 Unlock Threshold'
                        : 'Score Threshold',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF334155),
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _unlockCtrl,
                    enabled: !status.isSubmitting,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      hintText: 'Enter numeric score threshold (e.g. 30)',
                      prefixIcon: AtkCopyableIcon(
                        LucideIcons.gauge,
                        color: isCritical ? _rose600 : _indigo600,
                        size: 20,
                      ),
                      errorText: widget.editBoth ? null : status.error,
                      filled: true,
                      fillColor: AtkPalette.canvas,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AtkPalette.fieldOutline),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AtkPalette.fieldOutline),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: isCritical ? _rose600 : _indigo600,
                          width: 2,
                        ),
                      ),
                    ),
                  ),
                  if (widget.editBoth) ...[
                    const SizedBox(height: 16),
                    const Text(
                      'Critical Value Threshold',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF334155),
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _criticalCtrl,
                      enabled: !status.isSubmitting,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: InputDecoration(
                        hintText: 'Enter critical score threshold (e.g. 50)',
                        prefixIcon: const AtkCopyableIcon(
                          LucideIcons.bellRing,
                          color: _rose600,
                          size: 20,
                        ),
                        errorText: status.error,
                        filled: true,
                        fillColor: AtkPalette.canvas,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: AtkPalette.fieldOutline),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: AtkPalette.fieldOutline),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: _rose600, width: 2),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      alignment: WrapAlignment.end,
                      children: [
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AtkPalette.muted,
                            overlayColor: Colors.transparent,
                            side: const BorderSide(color: AtkPalette.fieldOutline),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 12,
                            ),
                          ),
                          onPressed: status.isSubmitting
                              ? null
                              : () => Navigator.of(context).pop(),
                          child: const Text(
                            'Cancel',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: isCritical ? _rose600 : _indigo600,
                            overlayColor: Colors.transparent,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 22,
                              vertical: 12,
                            ),
                          ),
                          onPressed: status.isSubmitting ? null : _submit,
                          child: status.isSubmitting
                              ? const LottieLoadingIndicator(
                                  size: 18,
                                  color: Colors.white,
                                )
                              : const Text(
                                  'Save Changes',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                        ),
                      ],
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

typedef _AddAdminDialogState = ({
  bool isSubmitting,
  bool isSendingOtp,
  String? otpEmail,
  bool obscurePassword,
  bool obscureConfirmPassword,
  String? error,
});

class _AddAdminDialog extends StatefulWidget {
  const _AddAdminDialog();

  @override
  State<_AddAdminDialog> createState() => _AddAdminDialogStateImpl();
}

class _AddAdminDialogStateImpl extends State<_AddAdminDialog> {
  static const _adminPrimary = AtkPalette.ink;
  static const _indigo600 = AtkPalette.brand;
  static const _rose600 = Color(0xFFE11D48);
  static const _rose50 = Color(0xFFFFF1F2);

  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();
  final _updates = StreamController<_AddAdminDialogState>();

  bool _isSubmitting = false;
  bool _isSendingOtp = false;
  String? _otpEmail;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  String? _error;

  _AddAdminDialogState get _current => (
    isSubmitting: _isSubmitting,
    isSendingOtp: _isSendingOtp,
    otpEmail: _otpEmail,
    obscurePassword: _obscurePassword,
    obscureConfirmPassword: _obscureConfirmPassword,
    error: _error,
  );

  void _emit(VoidCallback update) {
    if (!mounted) return;
    update();
    _updates.add(_current);
  }

  @override
  void dispose() {
    _updates.close();
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _otpCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    super.dispose();
  }

  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  Future<void> _sendOtp() async {
    if (_isSendingOtp || _isSubmitting) return;
    final email = _emailCtrl.text.trim().toLowerCase();
    if (!_emailPattern.hasMatch(email)) {
      _emit(() => _error = 'Enter a valid email address.');
      return;
    }
    _emit(() {
      _isSendingOtp = true;
      _error = null;
    });
    try {
      await AdminService.sendNewAdminOtp(email);
      _emit(() {
        _otpEmail = email;
        _otpCtrl.clear();
      });
    } catch (error) {
      _emit(() => _error = error.toString().replaceFirst('Exception: ', ''));
    } finally {
      _emit(() => _isSendingOtp = false);
    }
  }

  Future<void> _submit() async {
    if (_isSubmitting || _isSendingOtp) return;
    final name = _nameCtrl.text.trim();
    final email = _emailCtrl.text.trim().toLowerCase();
    final password = _passwordCtrl.text;
    final confirm = _confirmPasswordCtrl.text;

    if (name.length < 2) {
      _emit(() => _error = 'Enter full name (at least 2 characters).');
      return;
    }
    if (!_emailPattern.hasMatch(email)) {
      _emit(() => _error = 'Enter a valid email address.');
      return;
    }
    if (password.length < 8) {
      _emit(() => _error = 'Password must be at least 8 characters.');
      return;
    }
    if (password != confirm) {
      _emit(() => _error = 'Passwords do not match.');
      return;
    }

    if (_otpEmail != email) {
      _emit(() => _error = 'Send an OTP to this email first.');
      return;
    }
    final otp = _otpCtrl.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(otp)) {
      _emit(() => _error = 'Enter the six-digit email code.');
      return;
    }

    _emit(() {
      _isSubmitting = true;
      _error = null;
    });

    try {
      await AdminService.createAdmin(
        fullName: name,
        email: email,
        password: password,
        otp: otp,
      );
      if (mounted) Navigator.of(context).pop(email);
    } catch (e) {
      if (mounted) {
        _emit(() {
          _isSubmitting = false;
          _error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  InputDecoration _inputDecoration({
    required String hint,
    required IconData icon,
    String? helper,
    Widget? suffixIcon,
  }) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: AtkPalette.fieldOutline),
    );
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
      helperText: helper,
      helperStyle: const TextStyle(color: AtkPalette.muted, fontSize: 11),
      helperMaxLines: 2,
      prefixIcon: AtkCopyableIcon(icon, color: _indigo600, size: 19),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: AtkPalette.canvas,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: const BorderSide(color: _indigo600, width: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<_AddAdminDialogState>(
      stream: _updates.stream,
      initialData: _current,
      builder: (context, snapshot) {
        final state = snapshot.requireData;
        return Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          backgroundColor: Colors.white,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [_indigo600, Color(0xFF6366F1)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const AtkCopyableIcon(
                          LucideIcons.userRoundPlus,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Add New Admin',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 17,
                                color: _adminPrimary,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Grant another administrator access to view platform progress',
                              style: TextStyle(
                                fontSize: 11,
                                color: AtkPalette.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const AtkCopyableIcon(
                          LucideIcons.x,
                          color: Color(0xFF94A3B8),
                        ),
                        onPressed: state.isSubmitting
                            ? null
                            : () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  const Divider(height: 1, color: Color(0xFFF1F5F9)),
                  const SizedBox(height: 18),
                  if (state.error != null) ...[
                    Container(
                      padding: const EdgeInsets.all(10),
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: _rose50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0x4DE11D48)),
                      ),
                      child: Row(
                        children: [
                          const AtkCopyableIcon(
                            LucideIcons.circleAlert,
                            size: 16,
                            color: _rose600,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              state.error!,
                              style: const TextStyle(
                                color: _rose600,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const Text(
                    'Full Name',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF334155),
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    key: const ValueKey('new_admin_name_field'),
                    controller: _nameCtrl,
                    readOnly: state.isSubmitting,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) {
                      if (_error != null) _emit(() => _error = null);
                    },
                    decoration: _inputDecoration(
                      hint: 'e.g. Priya Sharma',
                      icon: LucideIcons.idCard,
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Email Address',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF334155),
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    key: const ValueKey('new_admin_email_field'),
                    controller: _emailCtrl,
                    readOnly: state.isSubmitting || state.isSendingOtp,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    enableSuggestions: false,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) {
                      _emit(() {
                        _otpEmail = null;
                        _otpCtrl.clear();
                        _error = null;
                      });
                    },
                    decoration: _inputDecoration(
                      hint: 'e.g. priya@novtek.com',
                      icon: LucideIcons.atSign,
                      helper:
                          'Can sign in on /admin using this email or the username before @',
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Email OTP',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF334155),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextField(
                          key: const ValueKey('new_admin_otp_field'),
                          controller: _otpCtrl,
                          readOnly: state.isSubmitting || state.isSendingOtp,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(6),
                          ],
                          textInputAction: TextInputAction.next,
                          decoration: _inputDecoration(
                            hint: 'Six-digit code',
                            icon: LucideIcons.keyRound,
                            helper: state.otpEmail == null
                                ? null
                                : 'Code sent. It expires in 10 minutes.',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: state.isSendingOtp || state.isSubmitting
                            ? null
                            : _sendOtp,
                        child: state.isSendingOtp
                            ? const LottieLoadingIndicator(
                                size: 20,
                                color: _indigo600,
                                semanticsLabel: 'Sending OTP',
                              )
                            : Text(state.otpEmail == null ? 'Send OTP' : 'Resend OTP'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Password',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF334155),
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    key: const ValueKey('new_admin_password_field'),
                    controller: _passwordCtrl,
                    readOnly: state.isSubmitting,
                    obscureText: state.obscurePassword,
                    autocorrect: false,
                    enableSuggestions: false,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) {
                      if (_error != null) _emit(() => _error = null);
                    },
                    decoration: _inputDecoration(
                      hint: 'Minimum 8 characters',
                      icon: LucideIcons.lockKeyhole,
                      suffixIcon: IconButton(
                        style: IconButton.styleFrom(
                          overlayColor: Colors.transparent,
                        ),
                        icon: AtkCopyableIcon(
                          state.obscurePassword
                              ? LucideIcons.eye
                              : LucideIcons.eyeOff,
                          size: 18,
                          color: const Color(0xFF94A3B8),
                        ),
                        onPressed: () => _emit(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Confirm Password',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF334155),
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    key: const ValueKey('new_admin_confirm_password_field'),
                    controller: _confirmPasswordCtrl,
                    readOnly: state.isSubmitting,
                    obscureText: state.obscureConfirmPassword,
                    autocorrect: false,
                    enableSuggestions: false,
                    textInputAction: TextInputAction.done,
                    onChanged: (_) {
                      if (_error != null) _emit(() => _error = null);
                    },
                    onSubmitted: (_) => _submit(),
                    decoration: _inputDecoration(
                      hint: 'Re-enter password',
                      icon: LucideIcons.shieldCheck,
                      suffixIcon: IconButton(
                        style: IconButton.styleFrom(
                          overlayColor: Colors.transparent,
                        ),
                        icon: AtkCopyableIcon(
                          state.obscureConfirmPassword
                              ? LucideIcons.eye
                              : LucideIcons.eyeOff,
                          size: 18,
                          color: const Color(0xFF94A3B8),
                        ),
                        onPressed: () => _emit(
                          () => _obscureConfirmPassword =
                              !_obscureConfirmPassword,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        TextButton(
                          style: TextButton.styleFrom(
                            foregroundColor: AtkPalette.muted,
                            overlayColor: Colors.transparent,
                          ),
                          onPressed: state.isSubmitting
                              ? null
                              : () => Navigator.of(context).pop(),
                          child: const Text(
                            'Cancel',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        FilledButton(
                          key: const ValueKey('new_admin_submit_button'),
                          style: FilledButton.styleFrom(
                            backgroundColor: _indigo600,
                            foregroundColor: Colors.white,
                            overlayColor: Colors.transparent,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 12,
                            ),
                          ),
                          onPressed: state.isSubmitting || state.isSendingOtp ? null : _submit,
                          child: state.isSubmitting
                              ? const LottieLoadingIndicator(
                                  size: 18,
                                  color: Colors.white,
                                )
                              : const Text(
                                  'Create Admin',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                        ),
                      ],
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
