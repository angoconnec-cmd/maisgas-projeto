import '../../../shared/widgets/browser_push_prompt.dart';
import '../../../shared/widgets/motion.dart';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import 'customer_home_screen.dart';
import 'addresses_screen.dart';
import '../../orders/presentation/customer_orders_screen.dart';

class CustomerMainScreen extends StatefulWidget {
  const CustomerMainScreen({super.key});

  @override
  State<CustomerMainScreen> createState() => _CustomerMainScreenState();
}

class _CustomerMainScreenState extends State<CustomerMainScreen> {
  final _visited = <int>{0};
  int _currentIndex = 0;

  final List<Widget> _screens = [
    const CustomerHomeScreen(),
    const CustomerOrdersScreen(),
    const AddressesScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Scaffold(
      body: Column(
        children: [
          const BrowserPushPrompt(isDriver: false),
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                for (var i = 0; i < _screens.length; i++)
                  if (_visited.contains(i))
                    Positioned.fill(
                      key: ValueKey(i),
                      child: IgnorePointer(
                        ignoring: i != _currentIndex,
                        child: ExcludeSemantics(
                          excluding: i != _currentIndex,
                          child: AnimatedOpacity(
                            opacity: i == _currentIndex ? 1 : 0,
                            duration: motion(context, 250),
                            child: TickerMode(
                              enabled: i == _currentIndex,
                              child: ExcludeFocus(
                                excluding: i != _currentIndex,
                                child: _screens[i],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 10,
              offset: const Offset(0, -5),
            ),
          ],
        ),
        child: Stack(
          children: [
            BottomNavigationBar(
              currentIndex: _currentIndex,
              onTap: (index) => setState(() {
                _visited.add(index);
                _currentIndex = index;
              }),
              backgroundColor: Colors.white,
              selectedItemColor: colors.primary,
              unselectedItemColor: Colors.grey,
              selectedLabelStyle: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
              unselectedLabelStyle: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
              type: BottomNavigationBarType.fixed,
              items: [
                BottomNavigationBarItem(
                  icon: AnimatedScale(
                    duration: motion(context, 180),
                    scale: _currentIndex == 0 ? 1.12 : 1,
                    child: const Icon(Icons.flash_on_rounded),
                  ),
                  label: 'Pedir',
                ),
                BottomNavigationBarItem(
                  icon: AnimatedScale(
                    duration: motion(context, 180),
                    scale: _currentIndex == 1 ? 1.12 : 1,
                    child: const Icon(Icons.inventory_2_outlined),
                  ),
                  label: 'Pedidos',
                ),
                BottomNavigationBarItem(
                  icon: AnimatedScale(
                    duration: motion(context, 180),
                    scale: _currentIndex == 2 ? 1.12 : 1,
                    child: const Icon(Icons.location_on_outlined),
                  ),
                  label: 'Moradas',
                ),
              ],
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: AnimatedAlign(
                  duration: motion(context, 250),
                  alignment: Alignment(_currentIndex - 1.0, 0),
                  child: FractionallySizedBox(
                    widthFactor: 1 / 3,
                    child: Center(
                      child: Container(
                        width: 24,
                        height: 2,
                        color: colors.primary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
