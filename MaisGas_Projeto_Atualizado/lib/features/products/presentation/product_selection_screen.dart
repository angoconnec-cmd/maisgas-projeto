import '../../../shared/widgets/motion.dart';

import 'package:flutter/material.dart';

import '../../../core/services/supabase_data_service.dart';
import '../../../shared/widgets/mais_gas_button.dart';
import 'product_details_screen.dart';

class ProductSelectionScreen extends StatefulWidget {
  const ProductSelectionScreen({super.key});

  @override
  State<ProductSelectionScreen> createState() => _ProductSelectionScreenState();
}

class _ProductSelectionScreenState extends State<ProductSelectionScreen> {
  int _selectedProduct = 0;
  int _quantity = 1;
  late Future<List<GasProduct>> _productsFuture;

  @override
  void initState() {
    super.initState();
    _productsFuture = SupabaseDataService.instance.fetchProducts();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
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
      body: FutureBuilder<List<GasProduct>>(
        future: _productsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting)
            return const Center(
              child: CircularProgressIndicator(color: Color(0xFFFF6D00)),
            );
          if (snapshot.hasError)
            return _ErrorState(
              onRetry: () => setState(
                () => _productsFuture = SupabaseDataService.instance
                    .fetchProducts(),
              ),
            );
          final products = snapshot.data ?? const <GasProduct>[];
          if (products.isEmpty)
            return const Center(child: Text('Nenhum produto disponível.'));
          final selectedIndex = _selectedProduct
              .clamp(0, products.length - 1)
              .toInt();
          final selected = products[selectedIndex];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Escolha a sua Botija',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      'Produtos disponíveis agora',
                      style: TextStyle(color: Colors.grey, fontSize: 15),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),
              SizedBox(
                height: 170,
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  scrollDirection: Axis.horizontal,
                  itemCount: products.length,
                  itemBuilder: (_, index) =>
                      _buildProductCard(products[index], index),
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.all(24),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 20)],
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            _qtyButton(Icons.remove, () {
                              if (_quantity > 1) setState(() => _quantity--);
                            }),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                              ),
                              child: MotionValue(
                                '$_quantity',
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            _qtyButton(Icons.add, () {
                              if (_quantity < 2) setState(() => _quantity++);
                            }, dark: true),
                          ],
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            const Text(
                              'Total estimado',
                              style: TextStyle(
                                color: Colors.grey,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                            MotionValue(
                              kwanzas(selected.price * _quantity),
                              style: const TextStyle(
                                color: Color(0xFFFF6D00),
                                fontWeight: FontWeight.w900,
                                fontSize: 26,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    MaisGasButton(
                      label: 'Solicitar entrega agora',
                      leadingIcon: Icons.local_shipping,
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ProductDetailsScreen(
                            product: selected,
                            initialQuantity: _quantity,
                          ),
                        ),
                      ),
                      fullWidth: true,
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildProductCard(GasProduct product, int index) {
    final selected = _selectedProduct == index;
    return GestureDetector(
      onTap: () => setState(() => _selectedProduct = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 145,
        margin: const EdgeInsets.only(right: 12),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFFDF1ED) : Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: selected ? const Color(0xFFFF6D00) : Colors.black12,
            width: 2,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Hero(
              tag: "botija-${product.id}",
              child: Icon(
                Icons.propane_tank,
                size: 48,
                color: selected ? const Color(0xFFFF6D00) : Colors.grey[300],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '${product.size}kg',
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
            ),
            MotionValue(
              kwanzas(product.price),
              style: TextStyle(
                color: selected ? const Color(0xFFFF6D00) : Colors.grey,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                product.name,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _qtyButton(IconData icon, VoidCallback onTap, {bool dark = false}) =>
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: dark ? const Color(0xFF1E1E1E) : const Color(0xFFF5F5F5),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            icon,
            color: dark ? Colors.white : Colors.black,
            size: 20,
          ),
        ),
      );
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.wifi_off, size: 44, color: Colors.grey),
          const SizedBox(height: 12),
          const Text('Não foi possivel carregar os produtos.'),
          const SizedBox(height: 12),
          TextButton(onPressed: onRetry, child: const Text('Tentar novamente')),
        ],
      ),
    ),
  );
}
