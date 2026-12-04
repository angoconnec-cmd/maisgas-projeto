import 'package:flutter/material.dart';

import '../../../shared/widgets/mais_gas_button.dart';
import 'account_type_screen.dart';

class WelcomeFeaturesScreen extends StatelessWidget {
  const WelcomeFeaturesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(
        0xFFFDF8F5,
      ), // Fundo pêssego suave fiel à imagem
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - 32,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      children: [
                        Container(
                          width: 80,
                          height: 80,
                          decoration: BoxDecoration(
                            color: const Color(0xFFFF5C22),
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFFFF5C22)
                                    .withOpacity(0.25),
                                blurRadius: 20,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.local_fire_department_rounded,
                            color: Colors.white,
                            size: 42,
                          ),
                        ),
                        const SizedBox(height: 20),
                        const Text(
                          '+Gás',
                          style: TextStyle(
                            fontSize: 48,
                            fontWeight: FontWeight.w900,
                            color: Colors.black,
                            letterSpacing: -2,
                          ),
                        ),
                        const Text(
                          'Gás em casa. Sem fila.',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFFFF5C22),
                          ),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 32),
                      child: Column(
                        children: [
                          _buildFeature(
                            icon: Icons.location_on_outlined,
                            title: 'Encontre perto de si',
                            desc: 'Veja no mapa vendedores e entregadores de gás na sua zona.',
                            iconColor: Colors.orange[800]!,
                          ),
                          const SizedBox(height: 20),
                          _buildFeature(
                            icon: Icons.compare_arrows_rounded,
                            title: 'Compare e escolha',
                            desc: 'Compare preços e previsão de chegada. Escolha quem prefere.',
                            iconColor: Colors.redAccent,
                          ),
                          const SizedBox(height: 20),
                          _buildFeature(
                            icon: Icons.shield_outlined,
                            title: 'Negócio directo',
                            desc: 'Ligamos quem compra a quem vende e entrega, sem intermediários escondidos.',
                            iconColor: const Color(0xFFE57373),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      children: [
                        MaisGasButton(
                          label: 'Começar',
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const AccountTypeScreen(),
                              ),
                            );
                          },
                          fullWidth: true,
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Namibe · Angola',
                          style: TextStyle(
                            color: Colors.black38,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildFeature({
    required IconData icon,
    required String title,
    required String desc,
    required Color iconColor,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: iconColor.withOpacity(0.12),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(icon, color: iconColor, size: 26),
        ),
        const SizedBox(width: 20),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 17,
                  color: Colors.black,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                desc,
                style: const TextStyle(
                  color: Colors.black54,
                  fontSize: 14,
                  height: 1.4,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

