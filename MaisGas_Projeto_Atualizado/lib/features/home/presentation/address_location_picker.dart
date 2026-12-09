import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/geo/namibe_region.dart';
import '../../../core/services/offline_street_lookup.dart';
import '../../../shared/widgets/dark_map_basemap.dart';
import '../../../shared/widgets/namibe_map.dart';

typedef PickAddressPoint =
    Future<LatLng?> Function(
      BuildContext context,
      AddressFix? gps,
      LatLng? pin,
    );

class AddressLocationPicker extends StatefulWidget {
  const AddressLocationPicker({
    super.key,
    this.gps,
    this.pin,
    this.showTiles = true,
  });

  final AddressFix? gps;
  final LatLng? pin;
  final bool showTiles;

  static Future<LatLng?> open(
    BuildContext context,
    AddressFix? gps,
    LatLng? pin,
  ) => showDialog<LatLng>(
    context: context,
    builder: (_) => AddressLocationPicker(gps: gps, pin: pin),
  );

  @override
  State<AddressLocationPicker> createState() => _AddressLocationPickerState();
}

class _AddressLocationPickerState extends State<AddressLocationPicker> {
  late final _map = MapController();
  late LatLng? _selected = NamibeRegion.onlyInside(widget.pin);
  bool _outsideTap = false;
  bool _mapReady = false;
  LatLng? get _rawGpsPoint {
    final gps = widget.gps;
    return gps == null ? null : LatLng(gps.latitude, gps.longitude);
  }

  double get _initialZoom {
    if (_selected != null) return 17;
    if (NamibeRegion.onlyInside(_rawGpsPoint) == null) return 14;
    final accuracy = widget.gps?.accuracy ?? double.infinity;
    if (accuracy <= 45) return 17;
    if (accuracy <= 400) return 15;
    return 12;
  }

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  void _zoom(double delta) {
    if (!_mapReady) return;
    _map.move(
      _map.camera.center,
      (_map.camera.zoom + delta)
          .clamp(NamibeRegion.minZoom, NamibeRegion.maxZoom)
          .toDouble(),
    );
  }

  void _selectPoint(LatLng point) {
    final valid = NamibeRegion.contains(point);
    setState(() {
      _outsideTap = !valid;
      if (valid) _selected = point;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colours = Theme.of(context).colorScheme;
    final rawGps = _rawGpsPoint;
    final gps = NamibeRegion.onlyInside(rawGps);
    final accuracy = widget.gps?.accuracy ?? 0;
    return AlertDialog(
      title: const Text('Marcar ponto no mapa'),
      constraints: const BoxConstraints(maxWidth: 630),
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      scrollable: true,
      content: SizedBox(
        width: 570,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _outsideTap
                  ? 'Escolha um ponto dentro da província do Namibe.'
                  : _selected == null
                  ? 'Aproxime o mapa e toque no local da entrega. O círculo do GPS é apenas uma estimativa.'
                  : 'Ponto marcado. Confirme se o marcador está no local da entrega.',
            ),
            if (rawGps != null && gps == null)
              const Text('O GPS indicou uma posição fora do Namibe.'),
            Wrap(
              spacing: 6,
              children: [
                TextButton(
                  onPressed: _mapReady
                      ? () => _map.move(NamibeRegion.city, 14)
                      : null,
                  child: const Text('Centrar no Namibe'),
                ),
                if (gps != null)
                  TextButton(
                    onPressed: _mapReady
                        ? () => _map.move(gps, _initialZoom)
                        : null,
                    child: const Text('Centrar no GPS'),
                  ),
              ],
            ),
            SizedBox(
              height: (MediaQuery.sizeOf(context).height * .38)
                  .clamp(190.0, 340.0)
                  .toDouble(),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    NamibeMap(
                      controller: _map,
                      center: _selected ?? gps,
                      zoom: _initialZoom,
                      showTiles: widget.showTiles,
                      onMapReady: () {
                        if (mounted) setState(() => _mapReady = true);
                      },
                      onPointTap: _selectPoint,
                      layers: [
                        if (gps != null &&
                            accuracy.isFinite &&
                            accuracy > 0 &&
                            accuracy <= 6000)
                          CircleLayer(
                            circles: [
                              CircleMarker(
                                point: gps,
                                radius: accuracy,
                                useRadiusInMeter: true,
                                color: colours.primary.withValues(alpha: .13),
                                borderColor: colours.primary.withValues(
                                  alpha: .65,
                                ),
                                borderStrokeWidth: 1.5,
                              ),
                            ],
                          ),
                        if (_selected case final selected?)
                          MarkerLayer(
                            markers: [
                              Marker(
                                point: selected,
                                width: 38,
                                height: 38,
                                child: Icon(
                                  Icons.gps_fixed,
                                  color: const Color(0xFFFF6A13),
                                  size: 32,
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                    Center(
                      child: IgnorePointer(
                        child: Icon(
                          Icons.add,
                          size: 22,
                          color: const Color(0xFFE8F1FF),
                        ),
                      ),
                    ),
                    PositionedDirectional(
                      top: 6,
                      end: 6,
                      child: Material(
                        borderRadius: BorderRadius.circular(10),
                        color: colours.surface,
                        child: Column(
                          children: [
                            IconButton(
                              onPressed: _mapReady ? () => _zoom(1) : null,
                              tooltip: 'Aproximar',
                              icon: const Icon(Icons.add),
                            ),
                            IconButton(
                              onPressed: _mapReady ? () => _zoom(-1) : null,
                              tooltip: 'Afastar',
                              icon: const Icon(Icons.remove),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (widget.showTiles)
                      const PositionedDirectional(
                        bottom: 0,
                        end: 0,
                        child: DarkMapAttribution(),
                      ),
                  ],
                ),
              ),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                icon: const Icon(Icons.add_location_alt_outlined),
                onPressed: _mapReady
                    ? () => _selectPoint(_map.camera.center)
                    : null,
                label: const Text('Marcar no centro do mapa'),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _selected == null
              ? null
              : () => Navigator.pop(context, _selected),
          child: const Text('Confirmar ponto'),
        ),
      ],
    );
  }
}
