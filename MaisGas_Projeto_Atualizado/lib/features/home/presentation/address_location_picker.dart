import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/services/offline_street_lookup.dart';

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
  static const _namibe = LatLng(-15.1961, 12.1522);
  static const _luanda = LatLng(-8.8383, 13.2344);
  late final _map = MapController();
  late LatLng? _selected = widget.pin;
  bool _mapReady = false;
  LatLng? get _gpsPoint {
    final gps = widget.gps;
    return gps == null ? null : LatLng(gps.latitude, gps.longitude);
  }

  double get _initialZoom {
    if (widget.pin != null) return 17;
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
      (_map.camera.zoom + delta).clamp(3.0, 19.0).toDouble(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colours = Theme.of(context).colorScheme;
    final gps = _gpsPoint;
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
              _selected == null
                  ? 'Aproxime o mapa e toque no local da entrega. O círculo do GPS é apenas uma estimativa.'
                  : 'Ponto marcado. Confirme se o marcador está no local da entrega.',
            ),
            Wrap(
              spacing: 6,
              children: [
                TextButton(
                  onPressed: _mapReady ? () => _map.move(_namibe, 14) : null,
                  child: const Text('Namibe'),
                ),
                TextButton(
                  onPressed: _mapReady ? () => _map.move(_luanda, 14) : null,
                  child: const Text('Luanda'),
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
                    FlutterMap(
                      mapController: _map,
                      options: MapOptions(
                        initialCenter: _selected ?? gps ?? _namibe,
                        initialZoom: _initialZoom,
                        minZoom: 3,
                        maxZoom: 19,
                        backgroundColor: colours.surfaceContainer,
                        interactionOptions: const InteractionOptions(
                          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                        ),
                        onMapReady: () {
                          if (mounted) setState(() => _mapReady = true);
                        },
                        onTap: (_, point) => setState(() => _selected = point),
                      ),
                      children: [
                        if (widget.showTiles)
                          TileLayer(
                            urlTemplate:
                                'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                            userAgentPackageName: 'ao.maisgas.mais_gas',
                            maxNativeZoom: 19,
                          ),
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
                                  color: colours.primary,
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
                          color: colours.onSurface,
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
                        child: ColoredBox(
                          color: Colors.white,
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 2,
                            ),
                            child: Text(
                              '© OpenStreetMap · openstreetmap.org/copyright',
                              style: TextStyle(
                                fontSize: 10,
                                color: Colors.black,
                              ),
                            ),
                          ),
                        ),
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
                    ? () => setState(() => _selected = _map.camera.center)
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
