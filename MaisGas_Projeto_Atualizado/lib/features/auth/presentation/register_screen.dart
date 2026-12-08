import 'driver_registration_screen.dart';
import 'package:flutter/material.dart';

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

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _registerWithEmail() async {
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
        password: password,
      );
      if (!mounted) return;
      if (response.session == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Confirme o seu email antes de entrar.'),
          ),
        );
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => LoginScreen(isVendor: widget.isVendor),
          ),
        );
      } else {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => widget.isVendor ? const DriverRegistrationScreen() : const CustomerMainScreen()),
          (route) => false,
        );
      }
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Não foi possivel criar a conta: $error')),
        );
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
              MaisGasButton(
                label: 'Criar conta com email',
                onPressed: _isLoading ? null : _registerWithEmail,
                isLoading: _isLoading,
                fullWidth: true,
              ),

              const SizedBox(height: 32),

              // DIVISOR
              Row(
                children: [
                  Expanded(
                    child: Divider(color: Colors.black.withOpacity(0.05)),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      'OU',
                      style: TextStyle(
                        color: Colors.grey,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Divider(color: Colors.black.withOpacity(0.05)),
                  ),
                ],
              ),

              const SizedBox(height: 32),

              // MANEIRA 2: GOOGLE (Social)
              _buildSocialButton(
                label: 'Registar com Google',
                onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Registo com Google sera adicionado depois.'),
                  ),
                ),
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

  Widget _buildSocialButton({
    required String label,
    required VoidCallback onPressed,
  }) {
    return InkWell(
      onTap: onPressed,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.black.withOpacity(0.05)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.account_circle_outlined,
              size: 24,
              color: Colors.redAccent,
            ),
            const SizedBox(width: 12),
            Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
          ],
        ),
      ),
    );
  }
}
