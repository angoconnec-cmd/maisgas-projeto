import 'package:shared_preferences/shared_preferences.dart';

import '../../../shared/widgets/local_gif.dart';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/mais_gas_button.dart';
import '../../auth/presentation/welcome_features_screen.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  final List<OnboardingData> _pages = [
    OnboardingData(
      title: 'O teu gás, sem complicações.',
      subtitle: 'Encontra botijas, compara preços e descobre fornecedores perto de ti.',
      image: const LocalGif(
        asset: 'assets/animations/onboarding/onboarding_gas.gif',
      ),
    ),
    OnboardingData(
      title: 'O gás está mais perto do que imaginas.',
      subtitle: 'Descobre fornecedores, compara distâncias e encontra opções na tua zona.',
      image: const LocalGif(
        asset: 'assets/animations/onboarding/onboarding_location.gif',
      ),
    ),
    OnboardingData(
      title: 'Acompanhe em Tempo Real',
      subtitle: 'Saiba exatamente onde está sua entrega e quando ela chegará na sua porta.',
      image: const LocalGif(
        asset: 'assets/animations/onboarding/onboarding_tracking.gif',
      ),
    ),
  ];

  @override
  void initState() {
    super.initState();
    for (final name in ['gas', 'location', 'tracking']) {
      LocalGif.preload('assets/animations/onboarding/onboarding_$name.gif');
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                onPageChanged: (int page) =>
                    setState(() => _currentPage = page),
                itemCount: _pages.length,
                itemBuilder: (context, index) {
                  return _OnboardingPageWidget(
                    data: OnboardingData(
                      title: _pages[index].title,
                      subtitle: _pages[index].subtitle,
                      image: index == _currentPage
                          ? KeyedSubtree(
                              key: ValueKey('gif-$index-$_currentPage'),
                              child: _pages[index].image,
                            )
                          : const SizedBox.shrink(),
                    ),
                  );
                },
              ),
            ),
            _buildBottomControls(colors),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomControls(AppColorPalette colors) {
    bool isLastPage = _currentPage == _pages.length - 1;
    final isCompact = MediaQuery.sizeOf(context).height < 700;

    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, isCompact ? 8 : 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              _pages.length,
              (index) => _buildDot(index, _currentPage, colors),
            ),
          ),
          SizedBox(height: isCompact ? 16 : 48),
          MaisGasButton(
            label: isLastPage ? 'Começar Agora' : 'Continuar',
            onPressed: () async {
              if (isLastPage) {
                await (await SharedPreferences.getInstance()).setBool(
                  'onboarding_complete',
                  true,
                );
                if (!context.mounted) return;
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const WelcomeFeaturesScreen(),
                  ),
                );
              } else {
                _pageController.nextPage(
                  duration: const Duration(milliseconds: 400),
                  curve: Curves.easeInOut,
                );
              }
            },
            fullWidth: true,
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: () async {
              await (await SharedPreferences.getInstance()).setBool(
                'onboarding_complete',
                true,
              );
              if (!context.mounted) return;
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (_) => const WelcomeFeaturesScreen(),
                ),
              );
            },
            child: Text(
              isLastPage ? 'Voltar' : 'Saltar',
              style: TextStyle(
                color: colors.secondaryText,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDot(int index, int current, AppColorPalette colors) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      height: 8,
      width: index == current ? 24 : 8,
      margin: const EdgeInsets.only(right: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        color: index == current
            ? colors.primary
            : colors.primary.withOpacity(0.2),
      ),
    );
  }
}

class _OnboardingPageWidget extends StatelessWidget {
  final OnboardingData data;
  const _OnboardingPageWidget({required this.data});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final imageHeight = (constraints.maxHeight * 0.42)
            .clamp(180.0, 320.0)
            .toDouble();

        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Column(
              children: [
                Container(
                  width: double.infinity,
                  height: imageHeight,
                  margin: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFDF8F5),
                    borderRadius: BorderRadius.circular(40),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Center(child: data.image),
                ),
                const SizedBox(height: 20),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Column(
                    children: [
                      Text(
                        data.title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w900,
                          height: 1.1,
                          letterSpacing: -1,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        data.subtitle,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 16,
                          color: Colors.black54,
                          height: 1.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        );
      },
    );
  }
}

class OnboardingData {
  final String title, subtitle;
  final Widget image;
  OnboardingData({
    required this.title,
    required this.subtitle,
    required this.image,
  });
}

