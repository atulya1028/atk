import 'package:atk/common/widgets/atk_icon_badge.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:atk/common/theme/atk_palette.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:atk/common/widgets/selectable_routes.dart';
import 'doctor_service.dart';
import 'doctor_specialization_picker.dart';
import '../common/services/http_helpers.dart';
import '../common/widgets/novtek_brand_widgets.dart';
import '../common/widgets/lottie_progress_widgets.dart';
import 'package:atk/common/widgets/atk_copyable_icon.dart';

class DoctorDashboardPage extends StatefulWidget {
  const DoctorDashboardPage({super.key, this.initialDoctor});

  final Map<String, dynamic>? initialDoctor;

  @override
  State<DoctorDashboardPage> createState() => _DoctorDashboardPageState();
}

typedef _DashboardUpdate = ({
  _DashboardData? data,
  String? error,
  bool isRefreshing,
  int selectedFilterIndex,
});

typedef _DashboardData = ({
  Map<String, dynamic> doctor,
  List<dynamic> matchingPatients,
  List<dynamic> allPatients,
  List<String> postcodes,
});

class _DoctorDashboardPageState extends State<DoctorDashboardPage>
    with WidgetsBindingObserver {
  final _dashboard = StreamController<_DashboardUpdate>.broadcast();
  _DashboardData? _latestData;
  int _requestId = 0;

  int _selectedFilterIndex = 2; // 0: Area, 1: Critical, 2: All

  static const Color _primaryColor = AtkPalette.clinical;
  static const Color _secondaryColor = AtkPalette.clinicalInk;

  void _emitDashboard({bool isRefreshing = false, String? error}) {
    if (!mounted || _dashboard.isClosed) return;
    _dashboard.add((
      data: _latestData,
      error: error,
      isRefreshing: isRefreshing,
      selectedFilterIndex: _selectedFilterIndex,
    ));
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadDashboardData();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _loadDashboardData(showFeedback: false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _dashboard.close();
    super.dispose();
  }

  Future<void> _loadDashboardData({bool showFeedback = false}) async {
    if (!mounted) return;
    final requestId = ++_requestId;
    _emitDashboard(isRefreshing: true);
    try {
      final result = await DoctorService.getPatients(forceRefresh: showFeedback);
      if (!mounted || requestId != _requestId) return;

      final isProfileComplete = (result['isProfileComplete'] as bool?) ?? true;
      if (!isProfileComplete) {
        final doc = (result['doctor'] as Map<String, dynamic>?) ?? {};
        Navigator.of(context).pushNamedAndRemoveUntil(
          '/doctor-setup',
          (_) => false,
          arguments: <String, dynamic>{
            'email': doc['email']?.toString(),
            'doctorId': doc['id']?.toString(),
          },
        );
        return;
      }

      final matchingPatients = (result['patients'] as List?) ?? const [];
      _latestData = (
        doctor: (result['doctor'] as Map<String, dynamic>?) ??
            _latestData?.doctor ?? widget.initialDoctor ?? const {},
        matchingPatients: matchingPatients,
        allPatients: (result['allPatients'] as List?) ?? matchingPatients,
        postcodes: ((result['doctorPincodes'] as List?) ?? const [])
            .map((pin) => pin.toString())
            .toList(),
      );
      _emitDashboard(isRefreshing: false);
      if (showFeedback && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Dashboard refreshed'),
            duration: Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } on SessionExpiredException {
      if (!mounted || requestId != _requestId) return;
      await DoctorService.signOut();
      if (!mounted) return;
      Navigator.of(context).pushNamedAndRemoveUntil('/doctor', (_) => false);
    } catch (error) {
      if (mounted && requestId == _requestId) {
        final message = error.toString().replaceFirst('Exception: ', '');
        _emitDashboard(isRefreshing: false, error: message);
        if (showFeedback) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Refresh failed: $message'),
              backgroundColor: Colors.red.shade700,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    }
  }

  Future<void> _showEditProfileDialog(
    Map<String, dynamic> doctor,
    List<String> doctorPincodes,
  ) async {
    final nameCtrl = TextEditingController(text: (doctor['fullName'] ?? doctor['name'])?.toString() ?? '');
    final customSpecCtrl = TextEditingController();
    final initialSpecs = parseDoctorSpecializations(
      doctor['specializations'],
      doctor['specialization'] ?? 'General Practitioner',
    );
    List<String> editSpecs = initialSpecs.isNotEmpty
        ? List<String>.from(initialSpecs)
        : ['General Practitioner'];
    String? specError;
    final phoneCtrl = TextEditingController(
      text: doctor['phoneNumber']?.toString() ?? '',
    );
    final pinInputCtrl = TextEditingController();
    final List<String> editPincodes = List<String>.from(doctorPincodes);
    String? pinError;
    final formKey = GlobalKey<FormState>();

    final updated = await showSelectableDialog<bool>(
      context: context,
      builder: (ctx) {
        bool isSaving = false;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            void addPin() {
              final raw = pinInputCtrl.text.trim();
              if (raw.isEmpty) {
                setDialogState(() => pinError = 'Enter a pincode to add');
                return;
              }
              if (raw.length < 2 || raw.length > 8) {
                setDialogState(() => pinError = 'Pincode must be between 2 and 8 characters');
                return;
              }
              if (!RegExp(r'^[a-zA-Z0-9\s]{2,8}$').hasMatch(raw)) {
                setDialogState(() => pinError = 'Pincode can only contain letters and numbers');
                return;
              }
              final normalized = raw.replaceAll(RegExp(r'\s+'), ' ').toUpperCase();
              final exists = editPincodes.any(
                (p) => p.replaceAll(RegExp(r'\s+'), '').toUpperCase() == normalized.replaceAll(' ', ''),
              );
              if (exists) {
                setDialogState(() => pinError = 'Pincode "$normalized" is already added');
                return;
              }
              setDialogState(() {
                editPincodes.add(normalized);
                pinInputCtrl.clear();
                pinError = null;
              });
            }

            void removePin(int i) {
              setDialogState(() {
                editPincodes.removeAt(i);
                if (editPincodes.isEmpty) {
                  pinError = 'At least one service pincode is required';
                }
              });
            }

            final dialogWidth = math.min(
              440.0,
              math.max(240.0, MediaQuery.sizeOf(context).width - 80),
            );
            return AlertDialog(
              insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: const Text(
                'Update Doctor Profile',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
              ),
              content: SizedBox(
                key: const ValueKey('doctor_edit_profile_dialog_body'),
                width: dialogWidth,
                child: Form(
                  key: formKey,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                      TextFormField(
                        controller: nameCtrl,
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        decoration: const InputDecoration(
                          labelText: 'Full Name',
                          hintText: 'e.g. Jane Doe (add Dr. manually if desired)',
                          prefixIcon: AtkCopyableIcon(LucideIcons.userRound),
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r"[a-zA-Z\s\.\'-]")),
                          LengthLimitingTextInputFormatter(60),
                        ],
                        validator: (v) {
                          final name = (v ?? '').trim();
                          if (name.isEmpty) return 'Doctor full name is mandatory';
                          if (name.length < 2) return 'Name must be at least 2 characters';
                          if (!RegExp(r"^[a-zA-Z\s\.\'-]{2,60}$").hasMatch(name)) {
                            return 'Enter a valid name with alphabetic characters only';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Clinical Specializations *',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 6),
                      DoctorSpecializationPicker(
                        selected: editSpecs,
                        customController: customSpecCtrl,
                        errorText: specError,
                        enabled: !isSaving,
                        accentColor: _primaryColor,
                        onChanged: (next) => setDialogState(() {
                          editSpecs = next;
                          specError = next.isEmpty
                              ? 'Select at least one specialization'
                              : null;
                        }),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: phoneCtrl,
                        keyboardType: TextInputType.phone,
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        decoration: const InputDecoration(
                          labelText: 'Phone Number',
                          hintText: '+91 9876543210 or 9876543210',
                          prefixIcon: AtkCopyableIcon(LucideIcons.phone),
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[\d+\-\s]')),
                          LengthLimitingTextInputFormatter(16),
                        ],
                        validator: (v) {
                          final phone = (v ?? '').trim();
                          if (phone.isEmpty) return 'Phone number is mandatory';
                          final digitsOnly = phone.replaceAll(RegExp(r'\D'), '');
                          if (digitsOnly.length < 10 || digitsOnly.length > 15) {
                            return 'Phone number must have between 10 and 15 digits';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            const Text(
                              'Service Pincodes / Coverage',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                            Text(
                              '${editPincodes.length} added',
                              style: const TextStyle(
                                fontSize: 12,
                                color: _primaryColor,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Text & numbers up to 8 chars. Area patients will match these postcodes.',
                        style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: pinInputCtrl,
                              textCapitalization: TextCapitalization.characters,
                              maxLength: 8,
                              decoration: const InputDecoration(
                                hintText: 'e.g. 302017, SW1A1AA',
                                prefixIcon: AtkCopyableIcon(LucideIcons.mapPin, size: 18),
                                counterText: '',
                                contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              ),
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9\s]')),
                                LengthLimitingTextInputFormatter(8),
                              ],
                              onFieldSubmitted: (_) => addPin(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: addPin,
                            style: FilledButton.styleFrom(
                              backgroundColor: _primaryColor,
                              overlayColor: Colors.transparent,
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                            ),
                            child: const Text('Add'),
                          ),
                        ],
                      ),
                      if (pinError != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          pinError ?? "",
                          style: TextStyle(color: Colors.red.shade700, fontSize: 11),
                        ),
                      ],
                      const SizedBox(height: 8),
                      if (editPincodes.isEmpty)
                        Text(
                          'No pincodes added yet. Add at least one pincode.',
                          style: TextStyle(color: Colors.orange.shade800, fontSize: 11),
                        )
                      else
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: List.generate(editPincodes.length, (i) {
                            return Chip(
                              label: Text(
                                editPincodes[i],
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                              deleteIcon: const AtkCopyableIcon(LucideIcons.x, size: 14),
                              deleteIconColor: Colors.red.shade600,
                              onDeleted: () => removePin(i),
                              backgroundColor: _primaryColor.withValues(alpha: 0.08),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                                side: BorderSide(color: _primaryColor.withValues(alpha: 0.25)),
                              ),
                            );
                          }),
                        ),
                  ],
                ),
              ),
            ),
          ),
              actions: [
                TextButton(
                  onPressed: isSaving ? null : () => Navigator.of(ctx).pop(false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: isSaving
                      ? null
                      : () async {
                          if (editSpecs.isEmpty) {
                            setDialogState(() => specError = 'Select at least one specialization');
                            return;
                          }
                          if (editPincodes.isEmpty) {
                            setDialogState(() => pinError = 'At least one service pincode is required');
                            return;
                          }
                          if ((formKey.currentState?.validate() ?? false)) {
                            setDialogState(() => isSaving = true);
                            try {
                              final cleanPincodes = editPincodes.join(', ');
                              await DoctorService.updateProfile(
                                name: nameCtrl.text.trim(),
                                specializations: editSpecs,
                                phoneNumber: phoneCtrl.text.trim(),
                                servicePincode: cleanPincodes,
                              );
                              if (ctx.mounted) {
                                Navigator.of(ctx).pop(true);
                              }
                            } catch (e) {
                              if (ctx.mounted) {
                                setDialogState(() => isSaving = false);
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  SnackBar(
                                    content: Text('Failed to update: $e'),
                                    backgroundColor: Colors.red.shade700,
                                  ),
                                );
                              }
                            }
                          }
                        },
                  style: FilledButton.styleFrom(
                    backgroundColor: _primaryColor,
                    overlayColor: Colors.transparent,
                  ),
                  child: isSaving
                      ? const LottieLoadingIndicator(
                          size: 20,
                          color: Colors.white,
                        )
                      : const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );

    nameCtrl.dispose();
    customSpecCtrl.dispose();
    phoneCtrl.dispose();
    pinInputCtrl.dispose();

    if (updated == true) {
      _loadDashboardData();
    }
  }

  Future<void> _signOut() async {
    var signedOut = false;
    await showLottieSignOutProgress(
      context: context,
      accentColor: Colors.red.shade700,
      onSignOut: () async {
        signedOut = true;
        try {
          await DoctorService.signOut();
        } catch (_) {}
      },
    );

    if (signedOut && mounted) {
      Navigator.of(context).pushNamedAndRemoveUntil('/doctor', (route) => false);
    }
  }

  void _openCardCategory(int index) {
    _selectedFilterIndex = index;
    _emitDashboard(isRefreshing: false);
  }

  Widget _buildCategoryInfoBanner(_DashboardData data) {
    final (:allPatients, :matchingPatients, :postcodes, doctor: _) = data;
    final criticalCount = allPatients.where((p) => p['isCriticalRisk'] == true).length;
    Color color;
    IconData icon;
    String title;
    String subtitle;

    if (_selectedFilterIndex == 0) {
      color = _primaryColor;
      icon = LucideIcons.mapPin;
      title = 'Area Patients (${matchingPatients.length})';
      subtitle = postcodes.isEmpty
          ? 'Showing patients residing in your service postcodes. None currently configured.'
          : 'Showing patients in your coverage area (${postcodes.join(', ')}). You have clinical oversight for these individuals.';
    } else if (_selectedFilterIndex == 1) {
      color = Colors.red.shade700;
      icon = LucideIcons.triangleAlert;
      title = 'Critical Risk Patients ($criticalCount)';
      subtitle =
          'Showing patients who meet the critical risk threshold across all pincodes, including patients with no pincode on file.';
    } else {
      color = Colors.indigo;
      icon = LucideIcons.usersRound;
      title = 'All Patients (${allPatients.length})';
      subtitle =
          'Complete directory of all registered participants across all geographical zones and risk profiles.';
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: AtkPalette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.24)),
        boxShadow: AtkPalette.cardShadow(color),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          AtkIconBadge(icon: icon, color: color, size: 38),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12.5,
                    color: AtkPalette.muted,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<dynamic> _displayedPatients(_DashboardData data) {
    final patients =
        _selectedFilterIndex == 0 ? data.matchingPatients : data.allPatients;
    final criticalPatients = patients.where(
      (patient) => patient['isCriticalRisk'] == true,
    );
    if (_selectedFilterIndex == 1) {
      return criticalPatients.toList();
    }
    return [
      ...criticalPatients,
      ...patients.where((patient) => patient['isCriticalRisk'] != true),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<_DashboardUpdate>(
      stream: _dashboard.stream,
      // Seed initialData so parent rebuilds never flash a null snapshot state.
      initialData: (
        data: _latestData,
        error: null,
        isRefreshing: _latestData == null,
        selectedFilterIndex: _selectedFilterIndex,
      ),
      builder: (context, snapshot) => _buildDashboard(snapshot.data),
    );
  }

  Widget _buildDashboard(_DashboardUpdate? update) {
    final data = update?.data ?? (
      doctor: widget.initialDoctor ?? const <String, dynamic>{},
      matchingPatients: const <dynamic>[],
      allPatients: const <dynamic>[],
      postcodes: const <String>[],
    );
    final (:doctor, :matchingPatients, :allPatients, :postcodes) = data;
    final displayedPatients = _displayedPatients(data);
    final error = update?.error;
    final rawDoctorName = (doctor['fullName'] ?? doctor['name'] ?? '').toString().trim();
    final doctorName = rawDoctorName.isNotEmpty ? rawDoctorName : 'Doctor';
    final email = doctor['email'] ?? '';
    final specList = parseDoctorSpecializations(
      doctor['specializations'],
      doctor['specialization'] ?? 'General Practitioner',
    );
    final specialization = (specList.isNotEmpty ? specList : ['General Practitioner']).join(' • ');
    final phone = doctor['phoneNumber'] ?? 'Not set';

    final criticalCount = allPatients.where((p) => p['isCriticalRisk'] == true).length;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final compactAppBar = screenWidth < 460;

    return Scaffold(
      backgroundColor: AtkPalette.canvas,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: NovtekBrandLockup(iconSize: 28, subtitle: 'CLINICAL DOCTOR'),
        ),
        backgroundColor: Colors.white,
        foregroundColor: _secondaryColor,
        elevation: 0,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: AtkPalette.outline),
        ),
        actions: [
          IconButton(
            icon: (update?.isRefreshing ?? false)
                ? const LottieLoadingIndicator(
                    size: 22,
                    color: _primaryColor,
                  )
                : const AtkCopyableIcon(LucideIcons.refreshCw),
            tooltip: 'Refresh',
            onPressed: (update?.isRefreshing ?? false)
                ? null
                : () => _loadDashboardData(showFeedback: true),
          ),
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
                  if (value == 'logout') {
                    _signOut();
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem<String>(
                    value: 'logout',
                    child: Row(
                      children: [
                        AtkCopyableIcon(
                          LucideIcons.logOut,
                          size: 19,
                          color: Color(0xFFE34F4F),
                        ),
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
                padding: EdgeInsets.symmetric(
                  horizontal: compactAppBar ? 8 : 10,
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
                      radius: 13,
                      backgroundColor: _primaryColor.withValues(alpha: 0.14),
                      child: Text(
                        doctorName.isNotEmpty
                            ? doctorName[0].toUpperCase()
                            : 'D',
                        style: const TextStyle(
                          color: _primaryColor,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    if (!compactAppBar) ...[
                      const SizedBox(width: 8),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: screenWidth < 640 ? 90 : 130,
                        ),
                        child: Text(
                          doctorName,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _secondaryColor,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(width: 4),
                    const AtkCopyableIcon(
                      LucideIcons.chevronDown,
                      size: 18,
                      color: AtkPalette.muted,
                    ),
                  ],
                ),
              ),
              ),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _loadDashboardData(showFeedback: true),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              // Doctor Profile Card
              Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: AtkPalette.doctorHeroGradient,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: AtkPalette.elevatedShadow(_primaryColor),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Stack(
                    children: [
                      Positioned(
                        right: -50,
                        top: -60,
                        child: ExcludeSemantics(
                          child: Container(
                            width: 220,
                            height: 220,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.12),
                              ),
                              color: Colors.white.withValues(alpha: 0.04),
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 56,
                                  height: 56,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.24,
                                      ),
                                    ),
                                  ),
                                  child: const AtkCopyableIcon(
                                    LucideIcons.briefcaseMedical,
                                    color: Colors.white,
                                    size: 26,
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        doctorName,
                                        style: const TextStyle(
                                          fontFamily: 'Inter',
                                          color: Colors.white,
                                          fontSize: 22,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -0.3,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        specialization,
                                        style: TextStyle(
                                          fontFamily: 'Inter',
                                          color: Colors.white.withValues(
                                            alpha: 0.86,
                                          ),
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.22,
                                      ),
                                    ),
                                  ),
                                  child: IconButton(
                                    onPressed: () =>
                                        _showEditProfileDialog(
                                          doctor,
                                          postcodes,
                                        ),
                                    icon: const AtkCopyableIcon(
                                      LucideIcons.pencil,
                                      color: Colors.white,
                                      size: 18,
                                    ),
                                    tooltip: 'Edit Profile',
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 18),
                            Divider(
                              color: Colors.white.withValues(alpha: 0.16),
                              height: 1,
                            ),
                            const SizedBox(height: 14),
                            Wrap(
                              spacing: 12,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.10),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      AtkCopyableIcon(
                                        LucideIcons.mail,
                                        color: Colors.white.withValues(
                                          alpha: 0.82,
                                        ),
                                        size: 14,
                                      ),
                                      const SizedBox(width: 7),
                                      Flexible(
                                        child: Text(
                                          email,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: 'Inter',
                                            color: Colors.white.withValues(
                                              alpha: 0.92,
                                            ),
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.10),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      AtkCopyableIcon(
                                        LucideIcons.phone,
                                        color: Colors.white.withValues(
                                          alpha: 0.82,
                                        ),
                                        size: 14,
                                      ),
                                      const SizedBox(width: 7),
                                      Flexible(
                                        child: Text(
                                          phone,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: 'Inter',
                                            color: Colors.white.withValues(
                                              alpha: 0.92,
                                            ),
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'Service Postcodes / Coverage:',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                color: Colors.white.withValues(alpha: 0.72),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.4,
                              ),
                            ),
                            const SizedBox(height: 8),
                            postcodes.isEmpty
                                ? Text(
                                    'No postcodes configured. Tap edit to assign service areas.',
                                    style: TextStyle(
                                      color: Colors.white.withValues(
                                        alpha: 0.72,
                                      ),
                                      fontSize: 12,
                                    ),
                                  )
                                : Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: postcodes.map((pin) {
                                      return Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 11,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(
                                            alpha: 0.16,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                          border: Border.all(
                                            color: Colors.white.withValues(
                                              alpha: 0.22,
                                            ),
                                          ),
                                        ),
                                        child: Text(
                                          pin,
                                          style: const TextStyle(
                                            fontFamily: 'Inter',
                                            color: Colors.white,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      );
                                    }).toList(),
                                  ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 24),

              // Overview Metrics Row
              LayoutBuilder(
                builder: (context, constraints) {
                  final cards = [
                    _MetricCard(
                      title: 'Area Patients',
                      value: '${matchingPatients.length}',
                      icon: LucideIcons.mapPin,
                      color: _primaryColor,
                      isSelected: _selectedFilterIndex == 0,
                      onTap: () => _openCardCategory(0),
                    ),
                    _MetricCard(
                      title: 'Critical Risk',
                      value: '$criticalCount',
                      icon: LucideIcons.triangleAlert,
                      color: Colors.red.shade700,
                      isSelected: _selectedFilterIndex == 1,
                      onTap: () => _openCardCategory(1),
                    ),
                    _MetricCard(
                      title: 'All Patients',
                      value: '${allPatients.length}',
                      icon: LucideIcons.usersRound,
                      color: Colors.indigo,
                      isSelected: _selectedFilterIndex == 2,
                      onTap: () => _openCardCategory(2),
                    ),
                  ];
                  if (constraints.maxWidth < 440) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < cards.length; i++) ...[
                          if (i > 0) const SizedBox(height: 10),
                          cards[i],
                        ],
                      ],
                    );
                  }
                  return Row(
                    children: [
                      for (var i = 0; i < cards.length; i++) ...[
                        if (i > 0) const SizedBox(width: 12),
                        Expanded(child: cards[i]),
                      ],
                    ],
                  );
                },
              ),

              const SizedBox(height: 16),

              // Category Explanatory Banner
              _buildCategoryInfoBanner(data),

              const SizedBox(height: 20),

              // Segmented Filter
              LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: constraints.maxWidth),
                    child: SegmentedButton<int>(
                      segments: [
                        ButtonSegment(
                          value: 0,
                          label: Text('Area (${matchingPatients.length})'),
                          icon: const AtkCopyableIcon(LucideIcons.navigation),
                        ),
                        ButtonSegment(
                          value: 1,
                          label: Text('Critical ($criticalCount)'),
                          icon: const AtkCopyableIcon(LucideIcons.siren),
                        ),
                        ButtonSegment(
                          value: 2,
                          label: Text('All (${allPatients.length})'),
                          icon: const AtkCopyableIcon(LucideIcons.list),
                        ),
                      ],
                      selected: {update?.selectedFilterIndex ?? _selectedFilterIndex},
                      onSelectionChanged: (set) =>
                          _openCardCategory(set.first),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 16),

              if (error != null && update?.data != null) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.red.shade200),
                  ),
                  child: Row(
                    children: [
                      AtkCopyableIcon(LucideIcons.triangleAlert, color: Colors.red.shade700, size: 18),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Refresh failed (showing cached data): $error',
                          style: TextStyle(fontSize: 12, color: Colors.red.shade900),
                        ),
                      ),
                      TextButton(
                        onPressed: () => _loadDashboardData(showFeedback: true),
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ],
              if (update == null || (update.isRefreshing && update.data == null)) ...[
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: LottieLoadingView(
                    message: 'Loading patient records...',
                    color: _primaryColor,
                  ),
                ),
              ] else if (error != null && update.data == null) ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.red.shade200),
                  ),
                  child: Row(
                    children: [
                      AtkCopyableIcon(LucideIcons.circleAlert, color: Colors.red.shade700),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          error,
                          style: TextStyle(color: Colors.red.shade900),
                        ),
                      ),
                      TextButton(
                        onPressed: _loadDashboardData,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ] else if (displayedPatients.isEmpty) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 48),
                  child: Center(
                    child: Column(
                      children: [
                        AtkCopyableIcon(
                          LucideIcons.userRoundSearch,
                          size: 64,
                          color: Colors.grey.shade400,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _selectedFilterIndex == 0
                              ? 'No patients found matching your service postcodes.'
                              : _selectedFilterIndex == 1
                                  ? 'No patients currently flagged with critical risk.'
                                  : 'No registered patients found.',
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 14,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        if (_selectedFilterIndex == 0 && postcodes.isEmpty) ...[
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: () => _showEditProfileDialog(doctor, postcodes),
                            child: const Text('Add your service postcodes'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ] else ...[
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: displayedPatients.length,
                  separatorBuilder: (_, index) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final patient = displayedPatients[index] as Map<String, dynamic>;
                    return _PatientCard(
                      patient: patient,
                      primaryColor: _primaryColor,
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  ),
);
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
    required this.isSelected,
    required this.onTap,
  });

  final String title;
  final String value;
  final IconData icon;
  final Color color;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      child: NoSplashInkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          decoration: BoxDecoration(
            color: isSelected
                ? color.withValues(alpha: 0.06)
                : AtkPalette.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isSelected ? color : AtkPalette.outline,
              width: isSelected ? 1.8 : 1.1,
            ),
            boxShadow: isSelected
                ? AtkPalette.cardShadow(color)
                : AtkPalette.cardShadow(),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(17),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 3.5,
                  color: isSelected ? color : color.withValues(alpha: 0.25),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          AtkIconBadge(icon: icon, color: color, size: 36),
                          const Spacer(),
                          if (isSelected)
                            AtkCopyableIcon(
                              LucideIcons.circleCheck,
                              size: 17,
                              color: color,
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        value,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                          color: AtkPalette.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        title,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12.5,
                          fontWeight: isSelected
                              ? FontWeight.w700
                              : FontWeight.w600,
                          color: isSelected ? color : AtkPalette.muted,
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
  }
}

class _PatientCard extends StatelessWidget {
  const _PatientCard({
    required this.patient,
    required this.primaryColor,
  });

  final Map<String, dynamic> patient;
  final Color primaryColor;

  @override
  Widget build(BuildContext context) {
    final name = patient['name'] ?? 'Anonymous Participant';
    final email = patient['email'] ?? '';
    final pin = patient['pinCode'] ?? 'No postcode';
    final gender = patient['gender'] ?? '';
    final age = patient['age'] != null && patient['age'].toString().isNotEmpty
        ? '${patient['age']}'
        : '';
    final isCritical = patient['isCriticalRisk'] == true;
    final maxScore = patient['maxScore'] ?? 0;
    final category = patient['surveyCategory'] ?? 'ADDICTION';
    final assessmentCount = (patient['assessmentCount'] as int?) ??
        (patient['submissions'] as List?)?.length ??
        0;

    final completedAt = DateTime.tryParse(
      patient['latestAssessmentCompletedAt']?.toString() ?? '',
    );
    final registeredAt = DateTime.tryParse(
      patient['registeredAt']?.toString() ?? '',
    );
    final timestamp = (completedAt ?? registeredAt)?.toLocal();
    final timestampLabel =
        completedAt != null ? 'Latest assessment' : 'Registered';
    final localizations = MaterialLocalizations.of(context);

    return Container(
      decoration: BoxDecoration(
        color: isCritical ? AtkPalette.criticalTint : AtkPalette.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isCritical ? AtkPalette.criticalBorder : AtkPalette.outline,
          width: isCritical ? 1.5 : 1.1,
        ),
        boxShadow: isCritical
            ? AtkPalette.cardShadow(AtkPalette.critical)
            : AtkPalette.cardShadow(),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(
                color: isCritical ? AtkPalette.critical : primaryColor,
                width: 4,
              ),
            ),
          ),
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AtkIconBadge(
                    icon: isCritical
                        ? LucideIcons.triangleAlert
                        : LucideIcons.userRound,
                    color: isCritical ? AtkPalette.critical : primaryColor,
                    size: 42,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                            color: AtkPalette.ink,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          email,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            color: AtkPalette.muted,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (isCritical)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AtkPalette.critical,
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: [
                          BoxShadow(
                            color: AtkPalette.critical.withValues(alpha: 0.26),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AtkCopyableIcon(
                            LucideIcons.siren,
                            size: 12,
                            color: Colors.white,
                          ),
                          SizedBox(width: 5),
                          Text(
                            'CRITICAL RISK',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Divider(
                color: isCritical
                    ? AtkPalette.criticalBorder
                    : AtkPalette.outline,
                height: 1,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _InfoBadge(icon: LucideIcons.mapPin, text: 'PIN: $pin'),
                  if (age.isNotEmpty)
                    _InfoBadge(icon: LucideIcons.calendar, text: age),
                  if (gender.isNotEmpty && gender != 'Not specified')
                    _InfoBadge(icon: LucideIcons.venusAndMars, text: gender),
                  _InfoBadge(
                    icon: LucideIcons.shapes,
                    text: category,
                    color: AtkPalette.brand,
                  ),
                ],
              ),
              if (timestamp != null || assessmentCount > 0) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: isCritical
                        ? Colors.white.withValues(alpha: 0.72)
                        : AtkPalette.canvasWarm,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isCritical
                          ? AtkPalette.criticalBorder
                          : AtkPalette.outline,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (timestamp != null)
                        Text(
                          '$timestampLabel • ${localizations.formatFullDate(timestamp)}'
                          ' • ${localizations.formatTimeOfDay(
                            TimeOfDay.fromDateTime(timestamp),
                            alwaysUse24HourFormat:
                                MediaQuery.alwaysUse24HourFormatOf(context),
                          )}',
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 12,
                            color: AtkPalette.muted,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      if (timestamp != null && assessmentCount > 0)
                        const SizedBox(height: 4),
                      if (assessmentCount > 0)
                        Text(
                          'Assessments: $assessmentCount submission(s) • Highest Score: $maxScore',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 12.5,
                            color: isCritical
                                ? AtkPalette.critical
                                : AtkPalette.inkSecondary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoBadge extends StatelessWidget {
  const _InfoBadge({
    required this.icon,
    required this.text,
    this.color,
  });

  final IconData icon;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final effectiveColor = color ?? Colors.grey.shade700;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: effectiveColor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AtkCopyableIcon(icon, size: 14, color: effectiveColor),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: effectiveColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
