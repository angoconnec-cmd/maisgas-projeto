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
    required String email,
    required String password,
  }) async {
    await GoogleAuthService.instance.cancelPending();
    return _client.auth.signUp(
      email: email,
      password: password,
      data: {'name': email.split('@').first, 'requested_driver': isDriver},
    );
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
      throw const AuthException('Esta conta está indisponível.');
    }
    return profile['role'] == 'driver' ||
        user.userMetadata?['requested_driver'] == true;
  }

  Future<Map<String, dynamic>> accountAccess() async =>
      Map<String, dynamic>.from(await _client.rpc('my_account_access') as Map);

  Future<void> submitSuspensionAppeal(String body) async {
    await _client.rpc('submit_suspension_appeal', params: {'p_body': body});
  }

  Future<void> signOut() => _client.auth.signOut();
}
