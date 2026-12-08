import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../../../core/services/offline_street_lookup.dart';
import '../../../core/services/supabase_data_service.dart';

typedef SaveDeliveryAddress =
    Future<DeliveryAddress> Function({
      required String label,
      required String street,
      required String reference,
      required String zoneId,
      double? latitude,
      double? longitude,
    });

class NewAddressDialog extends StatefulWidget {
  const NewAddressDialog({
    super.key,
    required this.zones,
    this.captureLocation,
    this.suggestStreet,
    this.saveAddress,
  });

  final List<DeliveryZone> zones;
  final Future<AddressFix> Function()? captureLocation;
  final Future<String?> Function(AddressFix)? suggestStreet;
  final SaveDeliveryAddress? saveAddress;

  @override
  State<NewAddressDialog> createState() => _NewAddressDialogState();
}

class _NewAddressDialogState extends State<NewAddressDialog> {
  final _label = TextEditingController(text: 'Casa');
  final _street = TextEditingController();
  final _reference = TextEditingController();
  String? _zone;
  String? _error;
  String? _locationNote;
  String? _suggestion;
  String? _autoFilled;
  AddressFix? _fix;
  bool _saving = false;
  bool _locating = false;

  @override
  void dispose() {
    _label.dispose();
    _street.dispose();
    _reference.dispose();
    super.dispose();
  }

  Future<AddressFix> _capture() async {
    // On the web the Permissions API can report denied even before a prompt.
    // The location request is initiated directly from the user's click.
    if (!kIsWeb) {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw const LocationServiceDisabledException();
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw const PermissionDeniedException('Localização não autorizada.');
      }
    }
    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 20),
      ),
    ).timeout(const Duration(seconds: 22));
    return (
      latitude: position.latitude,
      longitude: position.longitude,
      accuracy: position.accuracy,
    );
  }

  Future<void> _useLocation() async {
    if (_saving || _locating) return;
    setState(() {
      _locating = true;
      _locationNote = null;
      _error = null;
    });
    try {
      final fix = await (widget.captureLocation ?? _capture)();
      if (!mounted) return;
      String? street;
      bool lookupFailed = false;
      try {
        street =
            await (widget.suggestStreet ??
                    OfflineStreetLookup.instance.suggest)(fix)
                .timeout(const Duration(seconds: 5));
      } catch (_) {
        lookupFailed = true;
      }
      if (!mounted) return;
      setState(() {
        _fix = fix;
        _suggestion = street;
        final mayAutofill =
            _street.text.trim().isEmpty || _street.text == _autoFilled;
        if (mayAutofill) {
          _street.text = street ?? '';
          _autoFilled = street;
        }
        _locationNote = switch (street) {
          final String name when !mayAutofill =>
            'Ponto GPS captado. Rua sugerida: $name.',
          final String _ =>
            'Rua sugerida pelo GPS. Confirme o nome e acrescente o número da porta.',
          null when fix.accuracy > 45 =>
            'O GPS é aproximado. Preencha a rua e o número manualmente.',
          null when lookupFailed =>
            'Ponto GPS captado. A consulta de ruas falhou; preencha a morada manualmente.',
          null =>
            'Ponto GPS captado. Não foi possível identificar a rua com confiança. Preencha a morada manualmente.',
        };
      });
    } on TimeoutException {
      if (mounted)
        setState(
          () => _error =
              'O GPS demorou a responder. Tente de novo ou preencha a morada manualmente.',
        );
    } catch (_) {
      if (mounted)
        setState(
          () => _error =
              'Não foi possível obter o GPS. Verifique a permissão de localização ou preencha a morada manualmente.',
        );
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _removeFix() => setState(() {
    _fix = null;
    _suggestion = null;
    _autoFilled = null;
    _locationNote =
        'Ponto GPS retirado. Pode guardar a morada sem localização.';
  });

  Future<void> _save() async {
    final zone = _zone;
    if (_saving || _locating) return;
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
      final save =
          widget.saveAddress ?? SupabaseDataService.instance.addAddress;
      final address = await save(
        label: _label.text.trim(),
        street: _street.text.trim(),
        reference: _reference.text.trim(),
        zoneId: zone,
        latitude: _fix?.latitude,
        longitude: _fix?.longitude,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Morada guardada')));
      Navigator.pop(context, address);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Não foi possível guardar a morada.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      constraints: const BoxConstraints(maxWidth: 580),
      title: const Text('Nova morada'),
      content: SizedBox(
        width: 520,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.my_location),
              label: Text(
                _locating
                    ? 'A obter GPS…'
                    : _fix == null
                    ? 'Usar a minha localização'
                    : 'Actualizar localização',
              ),
              onPressed: _saving || _locating ? null : _useLocation,
            ),
            if (_locationNote != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Semantics(liveRegion: true, child: Text(_locationNote!)),
              ),
            if (_suggestion != null && _suggestion != _autoFilled)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: _saving || _locating
                      ? null
                      : () => setState(() {
                          _street.text = _suggestion!;
                          _autoFilled = _suggestion;
                          _locationNote =
                              'Confirme a rua e acrescente o número da porta.';
                        }),
                  child: const Text('Usar rua sugerida'),
                ),
              ),
            if (_fix != null)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: _saving || _locating ? null : _removeFix,
                  child: const Text('Retirar ponto GPS'),
                ),
              ),
            if (_suggestion != null)
              Text(
                '© OpenStreetMap · ODbL',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            const SizedBox(height: 8),
            TextField(
              controller: _label,
              enabled: !_saving,
              maxLength: 40,
              decoration: const InputDecoration(labelText: 'Nome'),
            ),
            TextField(
              controller: _street,
              enabled: !_saving,
              maxLength: 160,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Rua e número'),
            ),
            TextField(
              controller: _reference,
              enabled: !_saving,
              maxLength: 200,
              decoration: const InputDecoration(labelText: 'Referência'),
            ),
            DropdownButtonFormField<String>(
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Zona'),
              items: widget.zones
                  .map(
                    (zone) => DropdownMenuItem(
                      value: zone.id,
                      child: Text(zone.name),
                    ),
                  )
                  .toList(),
              onChanged: _saving ? null : (value) => _zone = value,
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _saving || _locating ? null : _save,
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
