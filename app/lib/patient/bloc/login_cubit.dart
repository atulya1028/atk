import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:atk/patient/services/api_client.dart';

class LoginState {
  const LoginState({
    this.isRegisterMode = false,
    this.obscurePassword = true,
    this.obscureConfirmPassword = true,
    this.otpSent = false,
    this.loading = false,
    this.sendingOtp = false,
    this.error,
    this.seconds = 0,
    this.profileComplete,
  });

  final bool isRegisterMode;
  final bool obscurePassword;
  final bool obscureConfirmPassword;
  final bool otpSent;
  final bool loading;
  final bool sendingOtp;
  final String? error;
  final int seconds;
  final bool? profileComplete;

  LoginState copyWith({
    bool? isRegisterMode,
    bool? obscurePassword,
    bool? obscureConfirmPassword,
    bool? otpSent,
    bool? loading,
    bool? sendingOtp,
    String? error,
    bool clearError = false,
    int? seconds,
    bool? profileComplete,
    bool clearProfileComplete = false,
  }) => LoginState(
    isRegisterMode: isRegisterMode ?? this.isRegisterMode,
    obscurePassword: obscurePassword ?? this.obscurePassword,
    obscureConfirmPassword:
        obscureConfirmPassword ?? this.obscureConfirmPassword,
    otpSent: otpSent ?? this.otpSent,
    loading: loading ?? this.loading,
    sendingOtp: sendingOtp ?? this.sendingOtp,
    error: clearError ? null : error ?? this.error,
    seconds: seconds ?? this.seconds,
    profileComplete: clearProfileComplete
        ? null
        : profileComplete ?? this.profileComplete,
  );
}

class LoginCubit extends Cubit<LoginState> {
  LoginCubit() : super(const LoginState());

  Timer? _timer;

  void clearError() => emit(state.copyWith(clearError: true));

  void showError(String message) => emit(state.copyWith(error: message));

  void togglePasswordVisibility() =>
      emit(state.copyWith(obscurePassword: !state.obscurePassword));

  void toggleConfirmPasswordVisibility() => emit(
    state.copyWith(obscureConfirmPassword: !state.obscureConfirmPassword),
  );

  void toggleAuthMode() {
    _timer?.cancel();
    emit(
      state.copyWith(
        isRegisterMode: !state.isRegisterMode,
        obscurePassword: true,
        obscureConfirmPassword: true,
        otpSent: false,
        seconds: 0,
        clearError: true,
        clearProfileComplete: true,
      ),
    );
  }

  void resetOtp() {
    _timer?.cancel();
    emit(state.copyWith(otpSent: false, seconds: 0, clearError: true));
  }

  Future<void> sendCode(
    String email, {
    String role = 'user',
    String? purpose,
  }) async {
    if (state.loading) return;
    emit(state.copyWith(loading: true, sendingOtp: true, clearError: true));
    try {
      await ApiClient.sendOtp(email, role: role, purpose: purpose);
      if (isClosed) return;
      emit(state.copyWith(loading: false, sendingOtp: false, otpSent: true, seconds: 60));
      _startCountdown();
    } on ApiException catch (error) {
      if (isClosed) return;
      emit(state.copyWith(loading: false, sendingOtp: false, error: error.message));
    } catch (e) {
      if (isClosed) return;
      emit(
        state.copyWith(
          loading: false, sendingOtp: false,
          error: e is ApiException
              ? e.message
              : 'Could not reach ${ApiClient.baseUrl}. Start the API and check the device address.',
        ),
      );
    }
  }

  Future<void> signIn(
    String email,
    String password, {
    String role = 'user',
  }) => _runAuthRequest(
    () => ApiClient.loginWithPassword(email, password, role: role),
  );

  Future<void> register({
    required String email,
    required String password,
    required String otp,
    String role = 'user',
  }) => _runAuthRequest(
    () => ApiClient.registerWithOtp(
      email: email,
      password: password,
      otp: otp,
      role: role,
    ),
  );

  Future<void> verify(String email, String code, {String role = 'user'}) =>
      _runAuthRequest(() => ApiClient.verifyOtp(email, code, role: role));

  Future<void> _runAuthRequest(Future<bool> Function() action) async {
    if (state.loading) return;
    emit(
      state.copyWith(
        loading: true,
        clearError: true,
        clearProfileComplete: true,
      ),
    );
    try {
      final profileComplete = await action();
      if (isClosed) return;
      emit(state.copyWith(loading: false, profileComplete: profileComplete));
    } on ApiException catch (error) {
      if (isClosed) return;
      emit(state.copyWith(loading: false, error: error.message));
    } catch (e) {
      if (isClosed) return;
      emit(
        state.copyWith(
          loading: false,
          error: e.toString().contains('Exception:')
              ? e.toString().replaceAll('Exception: ', '')
              : 'Could not reach the server. Check your connection and try again.',
        ),
      );
    }
  }

  void _startCountdown() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (isClosed) {
        timer.cancel();
        return;
      }
      if (state.seconds <= 1) {
        timer.cancel();
        emit(state.copyWith(seconds: 0));
      } else {
        emit(state.copyWith(seconds: state.seconds - 1));
      }
    });
  }

  @override
  Future<void> close() {
    _timer?.cancel();
    return super.close();
  }
}
