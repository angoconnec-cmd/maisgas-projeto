import 'package:flutter/material.dart';

import '../../../core/services/supabase_data_service.dart';
import '../../orders/presentation/payment_selection_screen.dart';
import 'new_address_dialog.dart';

class AddressesScreen extends StatefulWidget {
  const AddressesScreen({
    super.key,
    this.selectionMode = false,
    this.product,
    this.quantity = 1,
    this.pickOnly = false,
    this.initialAddressId,
  });

  final bool selectionMode;
  final GasProduct? product;
  final int quantity;
  final bool pickOnly;
  final String? initialAddressId;

  @override
  State<AddressesScreen> createState() => _AddressesScreenState();
}

class _AddressesScreenState extends State<AddressesScreen> {
  final _service = SupabaseDataService.instance;
  late Future<List<DeliveryAddress>> _addresses = _service.fetchAddresses();
  late Future<List<DeliveryZone>> _zones = _service.fetchZones();
  late String? _selected = widget.initialAddressId;

  bool get _isChoosing => widget.selectionMode || widget.pickOnly;

  void _reload() => setState(() {
    _addresses = _service.fetchAddresses();
    _zones = _service.fetchZones();
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('As minhas moradas'),
      actions: [
        IconButton(
          onPressed: _reload,
          icon: const Icon(Icons.refresh),
          tooltip: 'Atualizar',
        ),
      ],
    ),
    body: FutureBuilder(
      future: _addresses,
      builder: (context, addresses) => FutureBuilder(
        future: _zones,
        builder: (context, zones) {
          if (addresses.hasError || zones.hasError) {
            return Center(
              child: TextButton(
                onPressed: _reload,
                child: const Text('Erro ao carregar. Tentar novamente'),
              ),
            );
          }
          if (!addresses.hasData || !zones.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final available = {for (final zone in zones.data!) zone.id: zone};
          final selected = addresses.data!
              .where((a) => a.id == _selected)
              .firstOrNull;
          final zone = available[selected?.zoneId];
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (available.isEmpty)
                const Text('De momento não há zonas de entrega ativas.'),
              if (addresses.data!.isEmpty)
                const Text('Ainda não tem moradas guardadas.'),
              ...addresses.data!.map(
                (item) => Card(
                  child: ListTile(
                    selected: _selected == item.id,
                    onTap: _isChoosing && available.containsKey(item.zoneId)
                        ? () => setState(() => _selected = item.id)
                        : null,
                    title: Text(item.label),
                    subtitle: Text(
                      '${item.street} · ${available[item.zoneId]?.name ?? 'Zona indisponível'}',
                    ),
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: available.isEmpty
                    ? null
                    : () => _addAddress(zones.data!),
                icon: const Icon(Icons.add_location_alt_outlined),
                label: const Text('Adicionar morada'),
              ),
              if (_isChoosing)
                FilledButton(
                  onPressed:
                      zone == null ||
                          selected == null ||
                          (!widget.pickOnly && widget.product == null)
                      ? null
                      : () {
                          if (widget.pickOnly) {
                            Navigator.pop<DeliverySelection>(context, (
                              address: selected,
                              zone: zone,
                            ));
                            return;
                          }
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => PaymentSelectionScreen(
                                product: widget.product!,
                                quantity: widget.quantity,
                                address: selected,
                                zone: zone,
                              ),
                            ),
                          );
                        },
                  child: Text(
                    widget.pickOnly ? 'Usar esta morada' : 'Rever pedido',
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );

  Future<void> _addAddress(List<DeliveryZone> zones) async {
    final address = await showDialog<DeliveryAddress>(
      context: context,
      builder: (_) => NewAddressDialog(zones: zones),
    );
    if (!mounted || address == null) return;
    _selected = address.id;
    _reload();
  }
}
