import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/geo/namibe_region.dart';
import '../../../core/services/offline_street_lookup.dart';
import '../../../core/services/supabase_data_service.dart';
import 'address_location_picker.dart';
import '../../../shared/widgets/app_notice.dart';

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
    this.pickOnMap,
  });

  final List<DeliveryZone> zones;
  final Future<AddressFix> Function()? captureLocation;
  final Future<String?> Function(AddressFix)? suggestStreet;
  final SaveDeliveryAddress? saveAddress;
  final PickAddressPoint? pickOnMap;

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
  LatLng? _pin;
  bool _picking = false;

  static bool _accurate(AddressFix fix) =>
      fix.accuracy.isFinite && fix.accuracy > 0 && fix.accuracy <= 45;

  LatLng? get _pointToSave {
    final gps = _fix;
    return _pin ??
        (gps != null && _accurate(gps)
            ? LatLng(gps.latitude, gps.longitude)
            : null);
  }

  String _estimate(double metres) {
    if (!metres.isFinite || metres <= 0) return 'precisão desconhecida';
    if (metres < 1000) return 'precisão de cerca de ${metres.round()} m';
    return 'precisão de cerca de ${(metres / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';
  }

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

  Future<String?> _lookup(AddressFix fix) =>
      (widget.suggestStreet ?? OfflineStreetLookup.instance.suggest)(
        fix,
      ).timeout(const Duration(seconds: 5));

  void _applySuggestion(String? street) {
    _suggestion = street;
    if (_street.text.trim().isEmpty || _street.text == _autoFilled) {
      _street.text = street ?? '';
      _autoFilled = street;
    }
  }

  Future<void> _useLocation() async {
    if (_saving || _locating || _picking) return;
    setState(() {
      _locating = true;
      _locationNote = null;
      _error = null;
    });
    try {
      final fix = await (widget.captureLocation ?? _capture)();
      if (!mounted) return;
      if (!fix.latitude.isFinite ||
          !fix.longitude.isFinite ||
          fix.latitude.abs() > 85 ||
          fix.longitude.abs() > 180) {
        throw const FormatException('Invalid map location');
      }
      if (!NamibeRegion.contains(LatLng(fix.latitude, fix.longitude))) {
        setState(() {
          _fix = null;
          if (_pin == null) _applySuggestion(null);
          _locationNote =
              'O GPS indicou uma posição fora do Namibe. Pode '
              'marcar um ponto no mapa ou preencher a morada manualmente.';
        });
        return;
      }
      if (_pin != null || !_accurate(fix)) {
        setState(() {
          _fix = fix;
          if (_pin == null) _applySuggestion(null);
          _locationNote = _pin != null
              ? 'O ponto que marcou no mapa foi mantido.'
              : 'Localização aproximada (${_estimate(fix.accuracy)}). Ajuste o ponto no mapa para indicar o local da entrega.';
        });
        return;
      }
      String? street;
      try {
        street = await _lookup(fix);
      } catch (_) {
        // Keep the point and the manual form available if the street index fails.
      }
      if (!mounted) return;
      setState(() {
        _fix = fix;
        _applySuggestion(street);
        _locationNote = street == null
            ? 'Ponto GPS captado (${_estimate(fix.accuracy)}). Não foi possível identificar a rua; pode acertar o ponto no mapa ou preencher a morada.'
            : 'Rua sugerida pelo GPS: $street. Confirme a rua e acrescente o número.';
      });
    } on TimeoutException {
      if (mounted) {
        setState(
          () => _error =
              'O GPS demorou a responder. Tente de novo ou marque o ponto no mapa.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Não foi possível obter o GPS. Verifique a permissão ou marque o ponto no mapa.',
        );
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _adjustOnMap() async {
    if (_saving || _locating || _picking) return;
    setState(() {
      _picking = true;
      _error = null;
    });
    try {
      final pick = widget.pickOnMap ?? AddressLocationPicker.open;
      final point = await pick(context, _fix, _pin);
      if (!mounted || point == null || !NamibeRegion.contains(point)) return;
      String? street;
      try {
        // This is a point picked on the map; 10 m is the local street search
        // tolerance input, not a measurement of GPS accuracy.
        street = await _lookup((
          latitude: point.latitude,
          longitude: point.longitude,
          accuracy: 10.0,
        ));
      } catch (_) {
        // The confirmed pin can still be used when the street is unknown.
      }
      if (!mounted) return;
      setState(() {
        _pin = point;
        _applySuggestion(street);
        _locationNote = street == null
            ? 'Ponto confirmado no mapa. Preencha a rua e o número.'
            : 'Ponto confirmado no mapa. Rua sugerida: $street. Acrescente o número.';
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'O mapa não abriu. Ainda pode preencher a morada manualmente.',
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  void _removeFix() => setState(() {
    _fix = null;
    _pin = null;
    _suggestion = null;
    _autoFilled = null;
    _locationNote = 'Ponto retirado. Pode guardar a morada sem localização.';
  });

  Future<void> _save() async {
    final zone = _zone;
    if (_saving || _locating || _picking) return;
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
      final point = _pointToSave;
      final address = await save(
        label: _label.text.trim(),
        street: _street.text.trim(),
        reference: _reference.text.trim(),
        zoneId: zone,
        latitude: point?.latitude,
        longitude: point?.longitude,
      );
      if (!mounted) return;
      AppNotice.show(context, 'Morada guardada', tone: AppNoticeTone.success);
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
              onPressed: _saving || _locating || _picking ? null : _useLocation,
            ),
            if (_locationNote != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Semantics(liveRegion: true, child: Text(_locationNote!)),
              ),
            TextButton.icon(
              icon: const Icon(Icons.map_outlined),
              onPressed: _saving || _locating || _picking ? null : _adjustOnMap,
              label: const Text('Ajustar no mapa'),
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
            if (_fix != null || _pin != null)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: _saving || _locating || _picking
                      ? null
                      : _removeFix,
                  child: Text(
                    _pin == null
                        ? 'Retirar ponto GPS'
                        : 'Retirar ponto do mapa',
                  ),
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
          onPressed: _saving || _locating || _picking ? null : _save,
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
