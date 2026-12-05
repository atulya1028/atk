import 'dart:async';

import 'package:atk/common/theme/atk_palette.dart';
import 'package:atk/common/widgets/novtek_brand_widgets.dart';
import 'package:atk/patient/widgets/responsive_action.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:atk/patient/services/api_client.dart';
import 'package:atk/patient/widgets/responsive_content.dart';
import 'package:flutter/services.dart';
import '../../common/widgets/lottie_progress_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:atk/common/widgets/back_navigation_button.dart';

class ProfileSetupPage extends StatefulWidget {
  final bool isEditing;
  const ProfileSetupPage({super.key, this.isEditing = false});

  @override
  State<ProfileSetupPage> createState() => _ProfileSetupPageState();
}

typedef _ProfileFormState = ({
  bool isLoading,
  bool isSaving,
  String? loadError,
  bool isUnauthorized,
  String? selectedAgeGroup,
  String? selectedGender,
  String? selectedMaritalStatus,
});

class _ProfileSetupPageState extends State<ProfileSetupPage> {
  final _updates = StreamController<_ProfileFormState>.broadcast();

  _ProfileFormState get _currentState => (
    isLoading: _isLoading,
    isSaving: _isSaving,
    loadError: _loadError,
    isUnauthorized: _isUnauthorized,
    selectedAgeGroup: _selectedAgeGroup,
    selectedGender: _selectedGender,
    selectedMaritalStatus: _selectedMaritalStatus,
  );

  void _updateState(VoidCallback update) {
    if (!mounted) return;
    update();
    _updates.add(_currentState);
  }

  final _formKey = GlobalKey<FormState>();
  bool _isLoading = true;
  bool _isSaving = false;
  String? _loadError;
  bool _isUnauthorized = false;

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _pinController = TextEditingController();
  final TextEditingController _occupationController = TextEditingController();

  String? _selectedAgeGroup;
  String? _selectedGender;
  String? _selectedMaritalStatus;

  final List<String> _ageGroups = [
    '18-25',
    '26-35',
    '36-45',
    '46-55',
    '56-64',
    '65+',
  ];
  final List<String> _genders = [
    'Male',
    'Female',
    'Non-Binary',
    'Prefer not to say',
  ];
  final List<String> _maritalOptions = [
    'Single',
    'Married',
    'Divorced',
    'Widowed',
  ];

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  @override
  void dispose() {
    _updates.close();
    _nameController.dispose();
    _phoneController.dispose();
    _pinController.dispose();
    _occupationController.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    _updateState(() {
      _isLoading = true;
      _loadError = null;
      _isUnauthorized = false;
    });
    try {
      final profile = await ApiClient.getProfile();
      if (!mounted || profile == null) return;
      _nameController.text = profile['fullName'] as String? ?? '';
      _phoneController.text = profile['phoneNumber'] as String? ?? '';
      _pinController.text = profile['postcode'] as String? ?? '';
      _occupationController.text = profile['occupation'] as String? ?? '';
      _selectedAgeGroup = profile['ageGroup'] as String?;
      _selectedGender = profile['gender'] as String?;
      _selectedMaritalStatus = profile['maritalStatus'] as String?;
    } catch (error) {
      if (mounted) {
        if (error is ApiException) {
          _loadError = error.message;
          _isUnauthorized = error.isUnauthorized;
        } else {
          _loadError = 'Could not load your profile. Try again.';
        }
      }
    } finally {
      if (mounted) _updateState(() => _isLoading = false);
    }
  }

  Iterable<String> _withSavedOption(List<String> options, String? saved) sync* {
    yield* options;
    if (saved != null && !options.contains(saved)) yield saved;
  }

  Future<void> _submitProfile() async {
    if (_isSaving || !(_formKey.currentState?.validate() ?? false)) return;
    _updateState(() => _isSaving = true);
    try {
      final phone = _phoneController.text.trim();
      await ApiClient.saveProfile({
        'fullName': _nameController.text.trim(),
        'ageGroup': _selectedAgeGroup,
        'phoneNumber': phone.isEmpty ? null : phone,
        'postcode': _pinController.text.trim(),
        'occupation': _occupationController.text.trim(),
        'gender': _selectedGender,
        'maritalStatus': _selectedMaritalStatus,
      });
      if (!mounted) return;
      if (widget.isEditing) {
        Navigator.pop(context, true);
      } else {
        Navigator.pushNamedAndRemoveUntil(
          context,
          '/home',
          (_) => false,
          arguments: ModalRoute.of(context)?.settings.arguments,
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is ApiException
                  ? error.message
                  : 'Could not save your profile. Try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) _updateState(() => _isSaving = false);
    }
  }

  void _goBackToChooser() {
    Navigator.of(context).pushNamedAndRemoveUntil('/login', (_) => false);
  }

  void _goToLogin() {
    Navigator.of(context).pushNamedAndRemoveUntil('/patient/login', (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<_ProfileFormState>(
      stream: _updates.stream,
      initialData: _currentState,
      builder: (context, snapshot) =>
          _buildProfile(context, snapshot.requireData),
    );
  }

  Widget _buildProfile(BuildContext context, _ProfileFormState state) {
    return Scaffold(
      appBar: AppBar(
        leading: Center(
          child: BackNavigationButton(
            fallbackRoute: widget.isEditing ? '/home' : '/login',
            onPressed: widget.isEditing ? null : _goBackToChooser,
            enabled: !state.isSaving,
          ),
        ),
        title: Text(widget.isEditing ? 'Edit Profile' : 'Complete Profile'),
      ),
      body: PopScope<Object?>(
        canPop: widget.isEditing,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop && !widget.isEditing && !state.isSaving) {
            _goBackToChooser();
          }
        },
        child: state.isLoading
            ? const LottieLoadingView(message: 'Loading your profile…')
            : state.loadError != null
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(state.loadError ?? ""),
                    TextButton(
                      onPressed: state.isUnauthorized
                          ? _goToLogin
                          : _loadProfile,
                      child: Text(
                        state.isUnauthorized ? 'Sign in' : 'Retry',
                      ),
                    ),
                  ],
                ),
              )
            : SingleChildScrollView(
                padding: const EdgeInsets.all(20.0),
                child: ResponsiveContent(
                  maxWidth: 620,
                  child: Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: AtkPalette.surface,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: AtkPalette.outline),
                      boxShadow: AtkPalette.cardShadow(),
                    ),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Align(
                            alignment: Alignment.centerLeft,
                            child: AtkPillBadge(
                              icon: LucideIcons.userCheck,
                              label: 'PATIENT DEMOGRAPHICS',
                              color: AtkPalette.brand,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            widget.isEditing
                                ? 'Update your personal information below.'
                                : 'Please complete your profile to continue.',
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: AtkPalette.ink,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 22),
                        TextFormField(
                          maxLength: 30,
                          enabled: !state.isSaving,
                          controller: _nameController,
                          decoration: const InputDecoration(
                            labelText: 'Full Name',
                          ),
                          validator: (v) {
                            if ((v == null || v.trim().isEmpty)) {
                              return 'Full Name is mandatory';
                            }
                            if ((v.trim().length < 2 ||
                                v.trim().length > 100)) {
                              return 'Please enter a valid name';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),
                        DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: state.selectedAgeGroup,
                          decoration: const InputDecoration(
                            labelText: 'Age Group',
                          ),
                          items: _withSavedOption(
                                _ageGroups,
                                state.selectedAgeGroup,
                              )
                              .map(
                                (group) => DropdownMenuItem(
                                  value: group,
                                  child: Text(group),
                                ),
                              )
                              .toList(),
                          onChanged: state.isSaving
                              ? null
                              : (v) =>
                                  _updateState(() => _selectedAgeGroup = v),
                          validator: (v) =>
                              v == null ? 'Age selection is mandatory' : null,
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          maxLength: 15,
                          enabled: !state.isSaving,
                          controller: _phoneController,
                          decoration: const InputDecoration(
                            labelText: 'Phone Number (Optional)',
                          ),
                          keyboardType: TextInputType.phone,
                          validator: (v) {
                            if (v == null || v.trim().isEmpty) return null;
                            final phoneRegex = RegExp(r'^\+?[\d\s\-]{8,15}$');
                            if ((!phoneRegex.hasMatch(v.trim()))) {
                              return 'Please enter a valid phone number';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          maxLength: 8,
                          enabled: !state.isSaving,
                          controller: _pinController,
                          decoration: const InputDecoration(
                            labelText: 'Pincode / Postcode (Mandatory)',
                            hintText: 'e.g. 302017 or SW1A 1AA',
                          ),
                          keyboardType: TextInputType.text,
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[a-zA-Z0-9\s]'),
                            ),
                            LengthLimitingTextInputFormatter(8),
                          ],
                          validator: (v) {
                            final value = (v ?? '').trim();
                            if (value.isEmpty) {
                              return 'Pincode is mandatory';
                            }
                            if (value.length < 2 || value.length > 8) {
                              return 'Pincode must be between 2 and 8 characters';
                            }
                            if (!RegExp(r'^[a-zA-Z0-9\s]{2,8}$')
                                .hasMatch(value)) {
                              return 'Pincode can only contain letters and numbers (max 8 characters)';
                            }
                            return null;
                          },
                        ),

                        const SizedBox(height: 16),
                        DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: state.selectedGender,
                          decoration: const InputDecoration(
                            labelText: 'Gender (Mandatory)',
                          ),
                          items: _withSavedOption(_genders, state.selectedGender)
                              .map(
                                (g) =>
                                    DropdownMenuItem(value: g, child: Text(g)),
                              )
                              .toList(),
                          onChanged: state.isSaving
                              ? null
                              : (v) => _updateState(() => _selectedGender = v),
                          validator: (v) =>
                              v == null ? 'Gender is mandatory' : null,
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          enabled: !state.isSaving,
                          controller: _occupationController,
                          decoration: const InputDecoration(
                            labelText: 'Occupation (Mandatory)',
                          ),
                          validator: (v) => v == null || v.trim().isEmpty
                              ? 'Occupation is mandatory'
                              : v.trim().length > 100
                              ? 'Use 100 characters or fewer'
                              : null,
                        ),
                        const SizedBox(height: 16),
                        DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: state.selectedMaritalStatus,
                          decoration: const InputDecoration(
                            labelText: 'Marital Status (Mandatory)',
                          ),
                          items:
                              _withSavedOption(
                                    _maritalOptions,
                                    state.selectedMaritalStatus,
                                  )
                                  .map(
                                    (g) => DropdownMenuItem(
                                      value: g,
                                      child: Text(g),
                                    ),
                                  )
                                  .toList(),
                          onChanged: state.isSaving
                              ? null
                              : (v) => _updateState(
                                    () => _selectedMaritalStatus = v,
                                  ),
                          validator: (v) =>
                              v == null ? 'Marital status is mandatory' : null,
                        ),
                        const SizedBox(height: 32),
                        ResponsiveAction(
                          height: 40,
                          child: FilledButton(
                            onPressed: state.isSaving ? null : _submitProfile,
                            style: FilledButton.styleFrom(
                              overlayColor: Colors.transparent,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                              ),
                              minimumSize: const Size(0, 40),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: state.isSaving
                                ? const LottieLoadingIndicator(
                                    size: 24,
                                    color: Colors.white,
                                  )
                                : Text(
                                    widget.isEditing
                                        ? 'Save Changes'
                                        : 'Save & Continue',
                                  ),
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
