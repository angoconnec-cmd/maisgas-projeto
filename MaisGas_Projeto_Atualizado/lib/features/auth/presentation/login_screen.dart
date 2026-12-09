import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'google_sign_in_button.dart';
import 'email_confirmation_screen.dart';
import 'registration_terms.dart';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/mais_gas_button.dart';
import '../../home/presentation/customer_main_screen.dart';
import '../../auth/presentation/driver_registration_screen.dart';
import 'account_type_screen.dart';
import 'password_recovery_screen.dart';
import '../../../core/services/supabase_auth_service.dart';

/// Match only known failure codes, never display raw callback parameters.
bool hasRejectedAuthLink(Uri uri) {
  const known = {'otp_expired', 'flow_state_expired', 'flow_state_not_found'};
  if (known.contains(uri.queryParameters['error_code'])) return true;
  try {
    final fragment = Uri.splitQueryString(uri.fragment);
    return known.contains(fragment['error_code']);
  } on FormatException {
    return false;
  }
}

String loginErrorMessage(Object error) {
  if (error is AuthException) {
    if (error.code == 'invalid_credentials' || error.code == 'user_not_found') {
      return 'E-mail ou senha incorrectos. Confirme os dados ou recupere a senha.';
    }
    if (error.code == 'email_not_confirmed') {
      return 'Confirme o e-mail para entrar. Verifique a caixa de entrada e o spam.';
    }
    if (error.code == 'over_request_rate_limit' || error.statusCode == '429') {
      return 'Muitas tentativas. Aguarde um momento antes de tentar novamente.';
    }
  }
  return 'Não foi possível entrar. Verifique a ligação e tente novamente.';
}

class LoginScreen extends StatefulWidget {
  final bool isVendor;
  final bool rejectedAuthLink;
  const LoginScreen({
    super.key,
    this.isVendor = false,
    this.rejectedAuthLink = false,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _loginWithEmail() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (!email.contains('@') || password.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Informe um email e uma senha com pelo menos 6 caracteres.',
          ),
        ),
      );
      return;
    }
    setState(() => _isLoading = true);
    try {
      await SupabaseAuthService.instance.signInWithEmail(
        email: email,
        password: password,
      );
      final isDriver = await SupabaseAuthService.instance.isDriver();
      if (mounted) _navigateToHome(isDriver);
    } catch (error) {
      if (mounted &&
          error is AuthException &&
          error.code == 'email_not_confirmed') {
        await _confirmEmail();
      } else if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(loginErrorMessage(error))));
    }
    if (mounted) setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Scaffold(
      backgroundColor: const Color(
        0xFFFDF8F5,
      ), // Tom pêssego suave fiel às imagens
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: Navigator.canPop(context)
            ? IconButton(
                icon: const Icon(
                  Icons.arrow_back_ios_new,
                  color: Colors.black,
                  size: 20,
                ),
                onPressed: () => Navigator.pop(context),
              )
            : null,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 20),
              Text(
                widget.isVendor
                    ? 'Entrar como Vendedor'
                    : 'Bem-vindo de volta!',
                style: const TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w900,
                  color: Colors.black,
                  letterSpacing: -1,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                widget.isVendor
                    ? 'Acede à tua conta para gerir as tuas vendas e entregas.'
                    : 'Escolha uma das formas abaixo para aceder à sua conta.',
                style: const TextStyle(
                  color: Colors.black54,
                  fontSize: 16,
                  height: 1.4,
                  fontWeight: FontWeight.w500,
                ),
              ),
              if (widget.rejectedAuthLink)
                const Padding(
                  padding: EdgeInsets.only(top: 16),
                  child: Text(
                    'Este link expirou, já foi usado ou foi aberto '
                    'noutro navegador. Se já confirmaste, tenta entrar. Se '
                    'não, pede uma nova confirmação ou recupera a senha.',
                  ),
                ),
              const SizedBox(height: 48),

              // MANEIRA 1: TELEFONE
              _buildFieldLabel('Email e senha'),
              const SizedBox(height: 10),
              _buildEmailAndPasswordFields(),
              const SizedBox(height: 24),
              MaisGasButton(
                label: 'Entrar com email',
                onPressed: _isLoading ? null : _loginWithEmail,
                isLoading: _isLoading,
                fullWidth: true,
              ),

              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: _isLoading ? null : _recoverPassword,
                  child: const Text('Esqueci a senha'),
                ),
              ),

              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: _isLoading ? null : _confirmEmail,
                  child: const Text('Confirmar e-mail ou reenviar'),
                ),
              ),
              const SizedBox(height: 12),

              GoogleSignInButton(
                registration: false,
                driverForm: widget.isVendor,
                formBusy: _isLoading,
              ),
              const SizedBox(height: 12),

              const AuthLegalLinks(),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text(
                    'Ainda não tens conta? ',
                    style: TextStyle(color: Colors.black54, fontSize: 15),
                  ),
                  GestureDetector(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const AccountTypeScreen(),
                        ),
                      );
                    },
                    child: Text(
                      'Criar conta',
                      style: TextStyle(
                        color: colors.primary,
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmEmail() async {
    final confirmed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) =>
            EmailConfirmationScreen(initialEmail: _emailController.text.trim()),
      ),
    );
    if (confirmed == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('E-mail confirmado. Já podes entrar.')),
      );
    }
  }

  Future<void> _recoverPassword() async {
    if (kIsWeb) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => PasswordRecoveryRequestScreen(
            initialEmail: _emailController.text.trim(),
          ),
        ),
      );
      return;
    }
    try {
      if (await launchUrl(
        Uri.parse(recoveryWebAddress),
        mode: LaunchMode.externalApplication,
      ))
        return;
    } catch (_) {
      // The website is also available by entering its address manually.
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Abra o site do +Gás no navegador para recuperar a senha.',
          ),
        ),
      );
    }
  }

  void _navigateToHome(bool isDriver) {
    if (isDriver || widget.isVendor) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          builder: (_) =>
              const TermsAccessGate(destination: DriverRegistrationScreen()),
        ),
        (route) => false,
      );
    } else {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          builder: (_) =>
              const TermsAccessGate(destination: CustomerMainScreen()),
        ),
        (route) => false,
      );
    }
  }

  Widget _buildFieldLabel(String label) {
    return Text(
      label,
      style: const TextStyle(
        fontWeight: FontWeight.w800,
        fontSize: 14,
        color: Colors.black,
      ),
    );
  }

  Widget _buildEmailAndPasswordFields() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.black.withOpacity(0.05)),
      ),
      child: Column(
        children: [
          TextField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              hintText: 'seu@email.com',
              prefixIcon: Icon(Icons.email_outlined),
              border: InputBorder.none,
              contentPadding: EdgeInsets.all(18),
            ),
          ),
          const Divider(height: 1),
          TextField(
            controller: _passwordController,
            obscureText: true,
            decoration: const InputDecoration(
              hintText: 'Senha',
              prefixIcon: Icon(Icons.lock_outline),
              border: InputBorder.none,
              contentPadding: EdgeInsets.all(18),
            ),
          ),
        ],
      ),
    );
  }
}
