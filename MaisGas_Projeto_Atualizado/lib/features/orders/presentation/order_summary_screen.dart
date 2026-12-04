import 'package:flutter/material.dart';

class OrderSummaryScreen extends StatelessWidget {
  const OrderSummaryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, size: 18, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Pedido #ord-delivered-preview',
          style: TextStyle(color: Colors.grey, fontSize: 13, fontWeight: FontWeight.w600)),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Banner de Status
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.black.withOpacity(0.05)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: const BoxDecoration(color: Color(0xFFFDE1D7), shape: BoxShape.circle),
                    child: const Icon(Icons.check_circle, color: Color(0xFFFF6D00), size: 24),
                  ),
                  const SizedBox(width: 16),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Levantamento no Posto', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
                        Text('Contacto: +244 923 456 789', style: TextStyle(color: Colors.grey, fontSize: 13)),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 32),
            const Text('Gás entregue e verificado', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900, letterSpacing: -1)),
            const Text('Troca de vasilhame efetuada com sucesso.', style: TextStyle(color: Colors.grey, fontSize: 16, fontWeight: FontWeight.w500)),

            const SizedBox(height: 32),

            // Timeline de Status
            _buildStatusTimeline(),

            const SizedBox(height: 32),

            // Lembrete
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFFF4EDE2),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.local_fire_department, color: Color(0xFFD4A017), size: 24),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Lembrete de Troca de Botija', style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF8B6B0E))),
                        SizedBox(height: 4),
                        Text(
                          'Tenha preparada a sua botija vazia em bom estado para entregar ao estafeta. Apenas vasilhames compatíveis são aceites.',
                          style: TextStyle(color: Color(0xFF8B6B0E), fontSize: 12, height: 1.3),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 40),
            const Text('Detalhes do Pedido', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
            const SizedBox(height: 16),

            // Item do Pedido
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.network('https://static.escolakids.uol.com.br/2020/07/botijao-de-gas.jpg', width: 60, height: 60, fit: BoxFit.cover),
                ),
                const SizedBox(width: 16),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Sonangol Butano', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      Text('12kg · Válvula Rápida 27mm', style: TextStyle(color: Colors.grey, fontSize: 13)),
                      Text('Posto Sonangol Namibe', style: TextStyle(color: Colors.grey, fontSize: 13)),
                    ],
                  ),
                ),
                const Text('1 un.', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.black)),
              ],
            ),

            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Divider(),
            ),

            const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Total pago em Kz', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Colors.black54)),
                Text('3200 Kz', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Colors.black)),
              ],
            ),

            const SizedBox(height: 32),

            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () {},
                icon: const Icon(Icons.location_on, size: 18),
                label: const Text('Ver moradas e contactos', style: TextStyle(fontWeight: FontWeight.w900)),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  backgroundColor: const Color(0xFFF5F5F5),
                  side: BorderSide.none,
                  foregroundColor: Colors.black,
                ),
              ),
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusTimeline() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.black.withOpacity(0.05)),
      ),
      child: Column(
        children: [
          _buildTimelineItem('Confirmado', true),
          _buildTimelineItem('A Caminho', true),
          _buildTimelineItem('Chegada ao local', true),
          _buildTimelineItem('Troca Concluída', true, isLast: true),
        ],
      ),
    );
  }

  Widget _buildTimelineItem(String label, bool active, {bool isLast = false}) {
    return IntrinsicHeight(
      child: Row(
        children: [
          Column(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: active ? const Color(0xFFFF6D00) : Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFFF6D00), width: 2),
                ),
                child: active ? const Icon(Icons.check, size: 14, color: Colors.white) : null,
              ),
              if (!isLast)
                Expanded(child: Container(width: 2, color: active ? const Color(0xFFFF6D00) : Colors.grey[200])),
            ],
          ),
          const SizedBox(width: 16),
          Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Text(label, style: TextStyle(fontSize: 16, fontWeight: active ? FontWeight.w800 : FontWeight.w500, color: active ? Colors.black : Colors.grey)),
          ),
        ],
      ),
    );
  }
}

