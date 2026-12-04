import 'package:geolocator/geolocator.dart';
import 'package:flutter/material.dart';

import '../../../core/services/supabase_data_service.dart';
import '../../orders/presentation/payment_selection_screen.dart';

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
      builder: (_) => _NewAddressDialog(zones: zones),
    );
    if (!mounted || address == null) return;
    _selected = address.id;
    _reload();
  }
}

class _NewAddressDialog extends StatefulWidget {
  const _NewAddressDialog({required this.zones});
  final List<DeliveryZone> zones;

  @override
  State<_NewAddressDialog> createState() => _NewAddressDialogState();
}

class _NewAddressDialogState extends State<_NewAddressDialog> {
  final _label = TextEditingController(text: 'Casa');
  final _street = TextEditingController();
  final _reference = TextEditingController();
  String? _zone;
  String? _error;
  bool _saving = false;
  Position? _position;
  bool _locating = false;

  @override
  void dispose() {
    _label.dispose();
    _street.dispose();
    _reference.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final zone = _zone;
    if (_saving) return;
    if (zone == null ||
        _label.text.trim().length < 2 ||
        _street.text.trim().length < 5 ||
        _reference.text.trim().length < 3) {
      setState(
        () => _error = 'Indique o nome, a rua, uma referência e a zona.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final address = await SupabaseDataService.instance.addAddress(
        label: _label.text.trim(),
        street: _street.text.trim(),
        reference: _reference.text.trim(),
        zoneId: zone,
        latitude: _position?.latitude,
        longitude: _position?.longitude,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                Icon(Icons.check_circle, color: Color(0xff1e9e5a)),
                SizedBox(width: 8),
                Text('Morada guardada'),
              ],
            ),
          ),
        );
        Navigator.pop(context, address);
      }
    } catch (_) {
      if (mounted)
        setState(() {
          _saving = false;
          _error = 'Não foi possível guardar a morada.';
        });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      scrollable: true,
      title: const Text('Nova morada'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          OutlinedButton.icon(
            icon: const Icon(Icons.my_location),
            label: Text(
              _locating
                  ? 'A obter GPS…'
                  : _position == null
                  ? 'Usar a minha localização'
                  : 'Localização guardada',
            ),
            onPressed: _saving || _locating
                ? null
                : () async {
                    setState(() => _locating = true);
                    try {
                      var permission = await Geolocator.checkPermission();
                      if (permission == LocationPermission.denied)
                        permission = await Geolocator.requestPermission();
                      if (permission == LocationPermission.denied ||
                          permission == LocationPermission.deniedForever)
                        throw StateError('permission');
                      final point = await Geolocator.getCurrentPosition(
                        locationSettings: const LocationSettings(
                          accuracy: LocationAccuracy.high,
                          timeLimit: Duration(seconds: 20),
                        ),
                      );
                      if (mounted) setState(() => _position = point);
                    } catch (_) {
                      if (mounted)
                        setState(
                          () => _error =
                              'Ative o GPS e permita o acesso à localização.',
                        );
                    } finally {
                      if (mounted) setState(() => _locating = false);
                    }
                  },
          ),
          TextField(
            controller: _label,
            maxLength: 40,
            decoration: const InputDecoration(labelText: 'Nome'),
          ),
          TextField(
            controller: _street,
            maxLength: 160,
            decoration: const InputDecoration(labelText: 'Rua e número'),
          ),
          TextField(
            controller: _reference,
            maxLength: 200,
            decoration: const InputDecoration(labelText: 'Referência'),
          ),
          DropdownButtonFormField<String>(
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Zona'),
            items: widget.zones
                .map(
                  (zone) =>
                      DropdownMenuItem(value: zone.id, child: Text(zone.name)),
                )
                .toList(),
            onChanged: _saving ? null : (value) => _zone = value,
          ),
          if (_error != null) Text(_error!),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Guardar'),
        ),
      ],
    ),
  );
}
