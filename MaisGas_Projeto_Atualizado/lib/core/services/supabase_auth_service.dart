import 'package:supabase_flutter/supabase_flutter.dart';

import 'google_auth_service.dart';

class SupabaseAuthService {
  SupabaseAuthService._();

  static final instance = SupabaseAuthService._();

  SupabaseClient get _client => Supabase.instance.client;

  Future<AuthResponse> signInWithEmail({
    required String email,
    required String password,
  }) async {
    await GoogleAuthService.instance.cancelPending();
    return _client.auth.signInWithPassword(email: email, password: password);
  }

  Future<void> requestPasswordRecovery(String email) =>
      _client.auth.resetPasswordForEmail(
        email,
        redirectTo: 'https://maisgas-projeto.vercel.app/',
      );

  Future<AuthResponse> signUpWithEmail({
    bool isDriver = false,
    String? acceptedTerms,
    required String email,
    required String password,
  }) async {
    await GoogleAuthService.instance.cancelPending();
    return _client.auth.signUp(
      email: email,
      password: password,
      emailRedirectTo: 'https://maisgas-projeto.vercel.app/',
      data: {
        'name': email.split('@').first,
        'requested_driver': isDriver,
        if (acceptedTerms != null) 'accepted_terms_version': acceptedTerms,
      },
    );
  }

  Future<void> resendEmailConfirmation(String email) async {
    await _client.auth.resend(
      email: email,
      type: OtpType.signup,
      emailRedirectTo: 'https://maisgas-projeto.vercel.app/',
    );
  }

  Future<void> verifyEmailConfirmation({
    required String email,
    required String code,
  }) async {
    if (_client.auth.currentSession != null) {
      throw const AuthException('Session already active');
    }
    await GoogleAuthService.instance.cancelPending();
    final response = await _client.auth.verifyOTP(
      email: email,
      token: code,
      type: OtpType.signup,
    );
    if (response.session == null) {
      throw const AuthException('Confirmation session unavailable');
    }
    // Confirmation consumes the code; the user can now sign in normally.
    await _client.auth.signOut(scope: SignOutScope.local);
  }

  Future<void> requestPhoneOtp(String phone, {bool createUser = false}) {
    return _client.auth.signInWithOtp(
      phone: phone,
      shouldCreateUser: createUser,
    );
  }

  Future<AuthResponse> verifyPhoneOtp({
    required String phone,
    required String token,
  }) {
    return _client.auth.verifyOTP(
      phone: phone,
      token: token,
      type: OtpType.sms,
    );
  }

  Future<bool> isDriver() async {
    final user = _client.auth.currentUser;
    if (user == null) return false;
    final profile = await _client
        .from('profiles')
        .select('role,is_blocked,deleted_at')
        .eq('id', user.id)
        .single();
    if (profile['is_blocked'] == true || profile['deleted_at'] != null) {
      await signOut();
      throw const AuthException('Esta conta está indisponível.');
    }
    return profile['role'] == 'driver' ||
        user.userMetadata?['requested_driver'] == true;
  }

  Future<void> signOut() => _client.auth.signOut();
}
