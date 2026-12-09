import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/geo/delivery_destination.dart';
import '../../core/geo/google_maps_links.dart';
import '../../core/geo/namibe_region.dart';
import '../../core/services/supabase_data_service.dart';
import 'app_notice.dart';
import 'dark_map_basemap.dart';
import 'google_consultation_stub.dart'
    if (dart.library.js_interop) 'google_consultation_web.dart';
import 'namibe_map.dart';

typedef DeliveryFix = ({LatLng point, DateTime at});

class LiveDeliveryMap extends StatefulWidget {
  const LiveDeliveryMap({
    super.key,
    this.orderId,
    this.driverId,
    this.destination,
    this.compact = false,
    this.fullscreen = false,
    this.driverView = false,
    this.showTiles = true,
    this.openGoogleLink,
    this.showGoogleExplore = true,
    this.onShareLocation,
    this.street,
    this.reference,
    this.readFix,
    this.driverFixes,
  });

  final String? orderId, driverId, street, reference;
  final LatLng? destination;
  final bool compact, fullscreen, driverView, showTiles;
  final bool showGoogleExplore;
  final Future<bool> Function(Uri)? openGoogleLink;
  final Future<bool> Function()? onShareLocation;
  final Future<DeliveryFix?> Function()? readFix;
  final Stream<DeliveryFix> Function()? driverFixes;

  @override
  State<LiveDeliveryMap> createState() => _LiveDeliveryMapState();
}

class _LiveDeliveryMapState extends State<LiveDeliveryMap>
    with WidgetsBindingObserver {
  final _map = MapController();
  Timer? _timer;
  StreamSubscription<DeliveryFix>? _gps;
  DeliveryFix? _fix;
  LatLng? _previous;
  bool _ready = false, _loading = false, _failed = false;
  bool _outside = false, _requested = false, _starting = false, _follow = true;
  int _generation = 0;
  bool _sharing = false, _shared = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(widget.driverView ? _startGps() : _fetch());
    });
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || !TickerMode.of(context)) return;
      if (widget.driverView) {
        if (_fix != null) setState(() {});
      } else {
        unawaited(_fetch());
      }
    });
  }

  @override
  void didUpdateWidget(covariant LiveDeliveryMap old) {
    super.didUpdateWidget(old);
    if (old.orderId != widget.orderId || old.driverId != widget.driverId) {
      ++_generation;
      _fix = null;
      _previous = null;
      _outside = _failed = _loading = false;
      _follow = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_fetch());
      });
    }
  }

  Future<DeliveryFix?> _read(String orderId) async {
    final client = Supabase.instance.client;
    final query = client
        .from('driver_locations')
        .select('latitude,longitude,updated_at')
        .eq('order_id', orderId);
    final driverId = widget.driverId;
    final row =
        await (driverId == null ? query : query.eq('driver_id', driverId))
            .maybeSingle();
    if (row == null) return null;
    final at = DateTime.tryParse(row['updated_at'] as String);
    if (at == null) return null;
    return (
      point: LatLng(
        (row['latitude'] as num).toDouble(),
        (row['longitude'] as num).toDouble(),
      ),
      at: at,
    );
  }

  Future<void> _fetch() async {
    final id = widget.orderId;
    final read = widget.readFix;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (widget.driverView ||
        _loading ||
        (id == null && read == null) ||
        !TickerMode.of(context) ||
        (lifecycle != null && lifecycle != AppLifecycleState.resumed)) {
      return;
    }
    final generation = _generation;
    _loading = true;
    try {
      final fix = await (read != null ? read() : _read(id!)).timeout(
        const Duration(seconds: 10),
      );
      if (mounted && _generation == generation) _receive(fix);
    } catch (_) {
      if (mounted && _generation == generation) {
        setState(() => _failed = true);
      }
    } finally {
      if (_generation == generation) _loading = false;
    }
  }

  void _receive(DeliveryFix? fix) {
    final outside = fix != null && !NamibeRegion.contains(fix.point);
    final valid = outside ? null : fix;
    final moved = valid?.point != _fix?.point;
    setState(() {
      if (moved) _previous = _fix?.point;
      if (valid == null) _previous = null;
      _fix = valid;
      _outside = outside;
      _failed = false;
    });
    if (moved && _follow) _focus();
  }

  Stream<DeliveryFix> _positions() async* {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw StateError('GPS desactivado');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw StateError('GPS não autorizado');
    }
    // Android's geolocator caches its position stream. Use one-shot fixes for
    // the local preview so it can't replace the foreground sharing service.
    while (mounted) {
      final life = WidgetsBinding.instance.lifecycleState;
      if (life == null || life == AppLifecycleState.resumed) {
        final p = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 10),
          ),
        );
        if (!mounted) return;
        yield (point: LatLng(p.latitude, p.longitude), at: p.timestamp);
      }
      await Future<void>.delayed(const Duration(seconds: 4));
    }
  }

  Future<void> _startGps() async {
    if (_starting) return;
    setState(() {
      _requested = _starting = true;
      _failed = false;
    });
    await _gps?.cancel();
    if (!mounted) return;
    _gps = (widget.driverFixes ?? _positions)().listen(
      (fix) {
        if (!mounted) return;
        _starting = false;
        _receive(fix);
      },
      onError: (Object _) {
        if (!mounted) return;
        setState(() {
          _starting = false;
          _failed = true;
          _fix = null;
        });
      },
      onDone: () {
        if (mounted && !_failed) {
          setState(() {
            _starting = false;
            _failed = true;
          });
        }
      },
    );
  }

  void _focus() {
    if (!_ready) return;
    final point = _fix?.point;
    final destination = widget.destination;
    if (point != null && destination != null && point != destination) {
      _map.fitCamera(
        CameraFit.coordinates(
          coordinates: [point, destination],
          padding: const EdgeInsets.fromLTRB(40, 88, 40, 70),
          maxZoom: 16,
        ),
      );
    } else {
      _map.move(point ?? destination ?? NamibeRegion.city, 15);
    }
  }

  void _openMap() {
    final id = widget.orderId;
    final read = widget.readFix;
    final stream = id == null || read != null
        ? null
        : SupabaseDataService.instance.watchOrder(id);
    final destination = widget.destination;
    final showTiles = widget.showTiles;
    final showGoogleExplore = widget.showGoogleExplore;
    final openGoogleLink = widget.openGoogleLink;
    final driverId = widget.driverId;
    Widget fullMap({String? assigned, LatLng? target}) => LiveDeliveryMap(
      orderId: id,
      driverId: assigned,
      destination: target,
      fullscreen: true,
      showTiles: showTiles,
      showGoogleExplore: showGoogleExplore,
      openGoogleLink: openGoogleLink,
      readFix: read,
    );
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(
            title: Text(id == null ? 'Mapa do Namibe' : 'Entrega em directo'),
          ),
          body: SafeArea(
            child: stream == null
                ? fullMap(assigned: driverId, target: destination)
                : StreamBuilder<List<Map<String, dynamic>>>(
                    stream: stream,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return const Center(
                          child: Text(
                            'Não foi possível verificar o estado da entrega.',
                          ),
                        );
                      }
                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final order = snapshot.data!.firstOrNull;
                      if (order?['status'] != 'on_the_way' ||
                          order?['driver_id'] == null) {
                        return const Center(
                          child: Text('Esta entrega já não está a caminho.'),
                        );
                      }
                      return fullMap(
                        assigned: order!['driver_id'] as String,
                        target: deliveryDestination(order['address']),
                      );
                    },
                  ),
          ),
        ),
      ),
    );
  }

  Future<void> _openGoogle(Uri uri) async {
    try {
      if (await (widget.openGoogleLink ?? GoogleMapsLinks.open)(uri)) return;
    } catch (_) {
      // Keep the live map and the delivery address available.
    }
    if (mounted) {
      AppNotice.show(
        context,
        'Não foi possível abrir o Google Maps. Podes continuar no mapa do +Gás.',
        tone: AppNoticeTone.warning,
      );
    }
  }

  Future<void> _consultGoogle() async {
    final page = GoogleMapsLinks.consultationPage(web: kIsWeb, base: Uri.base);
    if (kIsWeb && widget.openGoogleLink == null) {
      try {
        if (await showGoogleConsultation(context, page)) return;
      } catch (_) {
        // If an embedded view is unavailable, open the public consultation page.
      }
    }
    if (mounted) await _openGoogle(page);
  }

  Widget _googleExploreButton() => Align(
    alignment: Alignment.centerRight,
    child: TextButton.icon(
      onPressed: _consultGoogle,
      icon: const Icon(Icons.map_outlined),
      label: const Text('Consultar Google Maps'),
    ),
  );

  Future<void> _share() async {
    final action = widget.onShareLocation;
    if (action == null || _sharing || _shared) return;
    setState(() => _sharing = true);
    try {
      final ok = await action();
      if (mounted) setState(() => _shared = ok);
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    unawaited(_gps?.cancel());
    _map.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_fetch());
  }

  @override
  Widget build(BuildContext context) {
    final fix = _fix;
    final point = fix?.point;
    final destination = widget.destination;
    final stale =
        fix == null ||
        DateTime.now().difference(fix.at) > const Duration(seconds: 60);
    final status = _failed
        ? widget.driverView
              ? 'GPS indisponível. Verifique a permissão e tente novamente.'
              : 'Ligação interrompida. A tentar novamente.'
        : _outside
        ? 'A localização recebida está fora do Namibe'
        : point != null
        ? stale
              ? 'Última posição há mais de 1 minuto'
              : widget.driverView
              ? 'GPS activo neste dispositivo'
              : 'Localização do entregador actualizada'
        : widget.driverView
        ? (_requested
              ? 'A aguardar sinal de GPS…'
              : 'Active o GPS para ver a sua posição')
        : widget.orderId == null && widget.readFix == null
        ? 'Mapa do Namibe'
        : 'A aguardar a localização do entregador';

    final map = ClipRRect(
      borderRadius: BorderRadius.circular(widget.fullscreen ? 0 : 20),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Listener(
            onPointerDown: (_) {
              if (_follow) setState(() => _follow = false);
            },
            child: NamibeMap(
              controller: _map,
              showTiles: widget.showTiles,
              center: destination ?? point,
              zoom: destination == null ? 13 : 15,
              onMapReady: () {
                _ready = true;
                if (point != null) _focus();
              },
              layers: [
                if (destination != null)
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: destination,
                        width: 44,
                        height: 44,
                        child: Semantics(
                          label: 'Destino da entrega',
                          child: Icon(
                            Icons.location_on,
                            color: Color(0xff75d7ff),
                            size: 40,
                          ),
                        ),
                      ),
                    ],
                  ),
                if (point != null)
                  TweenAnimationBuilder<double>(
                    key: ValueKey(point),
                    tween: Tween(begin: 0, end: 1),
                    duration: Duration(
                      milliseconds: MediaQuery.disableAnimationsOf(context)
                          ? 0
                          : 800,
                    ),
                    builder: (_, t, _) {
                      final from = _previous ?? point;
                      return MarkerLayer(
                        markers: [
                          Marker(
                            point: LatLng(
                              from.latitude +
                                  (point.latitude - from.latitude) * t,
                              from.longitude +
                                  (point.longitude - from.longitude) * t,
                            ),
                            width: 40,
                            height: 40,
                            child: Semantics(
                              label: widget.driverView
                                  ? 'Sua posição'
                                  : 'Posição do entregador',
                              child: CircleAvatar(
                                backgroundColor: stale
                                    ? Colors.grey.shade400
                                    : const Color(0xffff6a13),
                                foregroundColor: const Color(0xff14110f),
                                child: const Icon(Icons.delivery_dining),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
              ],
            ),
          ),
          if (widget.showTiles)
            const Positioned(bottom: 0, right: 0, child: DarkMapAttribution()),
          Positioned(
            top: 10,
            left: 10,
            right: 10,
            child: Material(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 9,
                  horizontal: 12,
                ),
                child: Text(status),
              ),
            ),
          ),
          if (!widget.fullscreen)
            Positioned(
              bottom: 24,
              left: 8,
              child: FilledButton.tonalIcon(
                onPressed: _openMap,
                icon: const Icon(Icons.fullscreen),
                label: Text(
                  widget.orderId == null
                      ? 'Explorar no mapa'
                      : 'Ver mapa completo',
                ),
              ),
            ),
          if (widget.fullscreen && (point != null || destination != null))
            Positioned(
              bottom: 24,
              right: 10,
              child: FloatingActionButton.small(
                heroTag: null,
                tooltip: 'Centrar posições',
                onPressed: () {
                  setState(() => _follow = true);
                  _focus();
                },
                child: const Icon(Icons.center_focus_strong),
              ),
            ),
        ],
      ),
    );
    if (!widget.fullscreen) {
      final preview = SizedBox(height: widget.compact ? 190 : 320, child: map);
      if (widget.driverView || !widget.showGoogleExplore) return preview;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [preview, _googleExploreButton()],
      );
    }
    if (!widget.driverView && destination == null) {
      if (!widget.showGoogleExplore) return map;
      return Column(
        children: [
          Expanded(child: map),
          _googleExploreButton(),
        ],
      );
    }
    final directions = widget.driverView
        ? GoogleMapsLinks.directions(destination)
        : null;
    final metres = point != null && destination != null && !stale && !_failed
        ? const Distance().as(LengthUnit.Meter, point, destination)
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: map),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.street?.isNotEmpty == true
                    ? widget.street!
                    : 'Destino da entrega',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (widget.reference?.isNotEmpty == true)
                Text(
                  'Referência: ${widget.reference}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              if (metres != null && metres.isFinite)
                Text(
                  metres < 1000
                      ? '${metres.round()} m em linha recta'
                      : '${(metres / 1000).toStringAsFixed(1).replaceAll('.', ',')} km em linha recta',
                ),
              if (widget.driverView)
                Wrap(
                  spacing: 8,
                  children: [
                    if (!_requested || _failed || _starting)
                      FilledButton.icon(
                        onPressed: _starting ? null : _startGps,
                        icon: const Icon(Icons.my_location),
                        label: Text(
                          _failed ? 'Tentar GPS novamente' : 'Activar meu GPS',
                        ),
                      ),
                    if (widget.onShareLocation != null)
                      OutlinedButton(
                        onPressed: _sharing || _shared ? null : _share,
                        child: Text(
                          _shared
                              ? 'Partilha iniciada'
                              : _sharing
                              ? 'A activar partilha…'
                              : 'Partilhar GPS com o cliente',
                        ),
                      ),
                    if (directions != null)
                      TextButton.icon(
                        onPressed: () => _openGoogle(directions),
                        icon: const Icon(Icons.open_in_new),
                        label: const Text('Direcções no Google Maps'),
                      ),
                  ],
                ),
              if (widget.showGoogleExplore)
                _googleExploreButton(),
            ],
          ),
        ),
      ],
    );
  }
}
