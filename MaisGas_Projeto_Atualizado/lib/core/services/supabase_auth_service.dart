import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseAuthService {
  SupabaseAuthService._();

  static final instance = SupabaseAuthService._();

  SupabaseClient get _client => Supabase.instance.client;

  Future<AuthResponse> signInWithEmail({
    required String email,
    required String password,
  }) {
    return _client.auth.signInWithPassword(email: email, password: password);
  }

  Future<AuthResponse> signUpWithEmail({
    required String email,
    required String password,
  }) {
    return _client.auth.signUp(
      email: email,
      password: password,
      data: {'name': email.split('@').first},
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
      await signOut();
      throw const AuthException('Esta conta está indisponível.');
    }
    return profile['role'] == 'driver';
  }

  Future<void> signOut() => _client.auth.signOut();
}
