import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class LiveDeliveryMap extends StatefulWidget {
  const LiveDeliveryMap({
    super.key,
    this.orderId,
    this.compact = false,
    this.fullscreen = false,
  });
  final String? orderId;
  final bool compact;
  final bool fullscreen;
  @override
  State<LiveDeliveryMap> createState() => _LiveDeliveryMapState();
}

class _LiveDeliveryMapState extends State<LiveDeliveryMap>
    with WidgetsBindingObserver {
  final map = MapController();
  Timer? timer;
  LatLng? point, previous;
  DateTime? updated;
  bool loading = false, failed = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) fetch();
    });
    timer = Timer.periodic(const Duration(seconds: 5), (_) => fetch());
  }

  @override
  void didUpdateWidget(covariant LiveDeliveryMap old) {
    super.didUpdateWidget(old);
    if (old.orderId != widget.orderId) {
      point = null;
      previous = null;
      updated = null;
      fetch();
    }
  }

  Future<void> fetch() async {
    if (loading ||
        widget.orderId == null ||
        !TickerMode.of(context) ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused)
      return;
    loading = true;
    final id = widget.orderId;
    try {
      final row = await Supabase.instance.client
          .from('driver_locations')
          .select('latitude,longitude,updated_at')
          .eq('order_id', id!)
          .maybeSingle();
      if (!mounted || widget.orderId != id) return;
      if (row != null) {
        final next = LatLng(
          (row['latitude'] as num).toDouble(),
          (row['longitude'] as num).toDouble(),
        );
        final first = point == null;
        setState(() {
          previous = point ?? next;
          point = next;
          updated = DateTime.tryParse(row['updated_at'] as String);
          failed = false;
        });
        if (first) map.move(next, 15);
      }
    } catch (_) {
      if (mounted) setState(() => failed = true);
    } finally {
      loading = false;
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    map.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) fetch();
  }

  @override
  Widget build(BuildContext context) {
    final stale =
        updated == null || DateTime.now().difference(updated!).inSeconds > 60;
    return SizedBox(
      height: widget.fullscreen
          ? double.infinity
          : widget.compact
          ? 190
          : 320,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          children: [
            FlutterMap(
              mapController: map,
              options: MapOptions(
                initialCenter: point ?? const LatLng(-15.1961, 12.1522),
                initialZoom: 13,
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'ao.maisgas.mais_gas',
                ),
                if (point != null)
                  TweenAnimationBuilder<double>(
                    key: ValueKey(updated),
                    tween: Tween(begin: 0, end: 1),
                    duration: Duration(
                      milliseconds: MediaQuery.disableAnimationsOf(context)
                          ? 0
                          : 900,
                    ),
                    builder: (_, t, __) => MarkerLayer(
                      markers: [
                        Marker(
                          point: LatLng(
                            previous!.latitude +
                                (point!.latitude - previous!.latitude) * t,
                            previous!.longitude +
                                (point!.longitude - previous!.longitude) * t,
                          ),
                          width: 44,
                          height: 44,
                          child: CircleAvatar(
                            backgroundColor: stale
                                ? Colors.grey
                                : const Color(0xffff6a13),
                            child: const Icon(
                              Icons.delivery_dining,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            Positioned(
              bottom: 0,
              right: 0,
              child: Container(
                color: Colors.white,
                child: const Text(
                  '© OpenStreetMap contributors',
                  style: TextStyle(fontSize: 10),
                ),
              ),
            ),
            Positioned(
              top: 8,
              left: 8,
              right: 8,
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    failed
                        ? 'Ligação interrompida. A tentar novamente.'
                        : point == null
                        ? widget.orderId == null
                              ? 'Mapa do Namibe · Explorar'
                              : 'A aguardar localização do entregador'
                        : stale
                        ? 'Última posição recebida há mais de 1 minuto'
                        : 'Localização do entregador atualizada',
                  ),
                ),
              ),
            ),
            if (widget.compact)
              Positioned(
                bottom: 20,
                left: 8,
                child: FilledButton.tonal(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => Scaffold(
                        appBar: AppBar(title: const Text('Acompanhar entrega')),
                        body: Center(
                          child: LiveDeliveryMap(
                            orderId: widget.orderId,
                            fullscreen: true,
                          ),
                        ),
                      ),
                    ),
                  ),
                  child: const Text('Explorar no mapa'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
