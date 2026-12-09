import 'driver_registration_screen.dart';

import 'package:flutter/material.dart';

import 'google_sign_in_button.dart';
import 'email_confirmation_screen.dart';
import 'registration_terms.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/mais_gas_button.dart';
import '../../home/presentation/customer_main_screen.dart';
import 'login_screen.dart';
import '../../../core/services/supabase_auth_service.dart';

class RegisterScreen extends StatefulWidget {
  final bool isVendor;

  const RegisterScreen({super.key, this.isVendor = false});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;
  late Future<TermsRelease?> _legalRelease = TermsRelease.current();
  bool _accepted = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _registerWithEmail(TermsRelease? release) async {
    if (_isLoading || (release != null && !_accepted)) return;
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
      final response = await SupabaseAuthService.instance.signUpWithEmail(
        email: email,
        isDriver: widget.isVendor,
        acceptedTerms: release?.version,
        password: password,
      );
      if (!mounted) return;
      if (response.session == null) {
        await Navigator.of(context).push<bool>(
          MaterialPageRoute<bool>(
            builder: (_) => EmailConfirmationScreen(initialEmail: email),
          ),
        );
        if (!mounted) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => LoginScreen(isVendor: widget.isVendor),
          ),
        );
      } else {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(
            builder: (_) => TermsAccessGate(
              destination: widget.isVendor
                  ? const DriverRegistrationScreen()
                  : const CustomerMainScreen(),
            ),
          ),
          (route) => false,
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _accepted = false;
          _legalRelease = TermsRelease.current();
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Não foi possível concluir o registo. Revê os dados e tenta novamente. '
              'Se já pediste um código, usa a opção de confirmação no login.',
            ),
          ),
        );
      }
    }
    if (mounted) setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Scaffold(
      backgroundColor: const Color(
        0xFFFDF8F5,
      ), // Fundo pêssego suave fiel às imagens
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new,
            color: Colors.black,
            size: 20,
          ),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 10),
              Text(
                widget.isVendor
                    ? 'Cria a tua conta de Vendedor'
                    : 'Cria a tua conta',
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
                    ? 'Começa a vender o teu gás para milhares de clientes.'
                    : 'Junta-te a nós para pedir o teu gás de forma rápida e segura.',
                style: const TextStyle(
                  color: Colors.black54,
                  fontSize: 16,
                  height: 1.4,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 40),

              // MANEIRA 1: TELEFONE (Principal)
              _buildFieldLabel('Email e senha'),
              const SizedBox(height: 10),
              _buildEmailAndPasswordFields(),
              const SizedBox(height: 24),
              FutureBuilder<TermsRelease?>(
                future: _legalRelease,
                builder: (context, snapshot) {
                  final release = snapshot.data;
                  final ready =
                      snapshot.connectionState == ConnectionState.done &&
                      !snapshot.hasError &&
                      (release == null || _accepted);
                  return Column(
                    children: [
                      AuthLegalLinks(release: release),
                      if (release != null)
                        CheckboxListTile(
                          value: _accepted,
                          onChanged: _isLoading
                              ? null
                              : (value) =>
                                    setState(() => _accepted = value == true),
                          title: const Text(
                            'Li e aceito os Termos de Utilização',
                          ),
                        ),
                      if (snapshot.hasError) ...[
                        const Text('Não foi possível verificar os termos.'),
                        TextButton(
                          onPressed: () => setState(() {
                            _accepted = false;
                            _legalRelease = TermsRelease.current();
                          }),
                          child: const Text('Tentar novamente'),
                        ),
                      ],
                      MaisGasButton(
                        label: 'Criar conta com email',
                        onPressed: _isLoading || !ready
                            ? null
                            : () => _registerWithEmail(release),
                        isLoading: _isLoading,
                        fullWidth: true,
                      ),
                      GoogleSignInButton(
                        registration: true,
                        driverForm: widget.isVendor,
                        formBusy: _isLoading || !ready,
                      ),
                    ],
                  );
                },
              ),

              const SizedBox(height: 48),

              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text(
                    'Já tens uma conta? ',
                    style: TextStyle(color: Colors.black54, fontSize: 15),
                  ),
                  GestureDetector(
                    onTap: () {
                      Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              LoginScreen(isVendor: widget.isVendor),
                        ),
                      );
                    },
                    child: Text(
                      'Inicia sessão',
                      style: TextStyle(
                        color: colors.primary,
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 30),
            ],
          ),
        ),
      ),
    );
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
