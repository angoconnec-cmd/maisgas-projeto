import '../../../shared/widgets/motion.dart';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

class VendorsMapScreen extends StatefulWidget {
  const VendorsMapScreen({super.key});

  @override
  State<VendorsMapScreen> createState() => _MapState();
}

class _MapState extends State<VendorsMapScreen>
    with SingleTickerProviderStateMixin {
  late final camera = AnimationController(vsync: this)..addListener(_pan);
  LatLng? origin, target;
  void _pan() {
    if (origin == null || target == null) return;
    final t = Curves.easeOutCubic.transform(camera.value);
    map.move(
      LatLng(
        origin!.latitude + (target!.latitude - origin!.latitude) * t,
        origin!.longitude + (target!.longitude - origin!.longitude) * t,
      ),
      map.camera.zoom,
    );
  }

  final map = MapController();
  final cards = ScrollController();
  int selected = -1;
  final points = const [LatLng(-15.1905, 12.1450), LatLng(-15.2020, 12.1600)];
  void select(int i) {
    setState(() => selected = i);
    origin = map.camera.center;
    target = points[i];
    camera.duration = motion(context, 320);
    camera.forward(from: 0);
    if (cards.hasClients)
      cards.animateTo(
        (i * 276.0).clamp(0, cards.position.maxScrollExtent),
        duration: motion(context, 350) == Duration.zero
            ? const Duration(microseconds: 1)
            : motion(context, 350),
        curve: Curves.easeOutCubic,
      );
  }

  @override
  void dispose() {
    camera.dispose();
    cards.dispose();
    map.dispose();
    super.dispose();
  }

  static const _namibe = LatLng(-15.1961, 12.1522);
  static const _orange = Color(0xFFFF6D00);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          FlutterMap(
            mapController: map,
            options: const MapOptions(
              initialCenter: _namibe,
              initialZoom: 13.2,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'ao.maisgas.mais_gas',
              ),
              MarkerLayer(
                markers: [
                  Marker(
                    point: _namibe,
                    width: 52,
                    height: 52,
                    child: const Icon(
                      Icons.location_on,
                      color: _orange,
                      size: 48,
                    ),
                  ),
                  for (final (i, point) in points.indexed)
                    Marker(
                      point: point,
                      width: 48,
                      height: 48,
                      child: GestureDetector(
                        onTap: () => select(i),
                        child: AnimatedScale(
                          scale: selected == i ? 1 : .82,
                          duration: motion(context, 220),
                          curve: Curves.easeOutBack,
                          child: _vendorMarker(),
                        ),
                      ),
                    ),
                  Marker(
                    point: const LatLng(-15.1840, 12.1680),
                    width: 48,
                    height: 48,
                    child: _vendorMarker(),
                  ),
                ],
              ),
            ],
          ),
          Positioned(
            top: 50,
            left: 20,
            child: CircleAvatar(
              backgroundColor: Colors.white,
              child: IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.black),
                onPressed: () => Navigator.pop(context),
              ),
            ),
          ),
          Positioned(
            top: 50,
            left: 80,
            right: 20,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(30),
                boxShadow: const [
                  BoxShadow(color: Colors.black12, blurRadius: 10),
                ],
              ),
              child: const Row(
                children: [
                  Icon(Icons.location_on, color: _orange, size: 20),
                  SizedBox(width: 10),
                  Text(
                    'Vendedores perto de si · Namibe',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Spacer(),
                  Icon(Icons.my_location, color: _orange, size: 20),
                ],
              ),
            ),
          ),
          Positioned(bottom: 0, left: 0, right: 0, child: _buildVendorsPanel()),
          const Positioned(
            bottom: 292,
            right: 16,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.all(Radius.circular(8)),
              ),
              child: Padding(
                padding: EdgeInsets.all(6),
                child: Text('© OpenStreetMap', style: TextStyle(fontSize: 10)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static Widget _vendorMarker() => Container(
    decoration: const BoxDecoration(color: _orange, shape: BoxShape.circle),
    child: const Icon(
      Icons.local_fire_department,
      color: Colors.white,
      size: 26,
    ),
  );

  Widget _buildVendorsPanel() {
    return Container(
      height: 280,
      padding: const EdgeInsets.all(24),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 20),
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '3 entregadores disponíveis',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
              ),
              Text(
                'Mais proximos',
                style: TextStyle(
                  color: Colors.grey,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Expanded(
            child: ListView(
              controller: cards,
              scrollDirection: Axis.horizontal,
              children: [
                _buildVendorCard(
                  'Gas da Maria',
                  'Namibe · 0.8 km',
                  '~18 min',
                  '3200 Kz',
                ),
                const SizedBox(width: 16),
                _buildVendorCard(
                  'Namibe Gas',
                  'Sacomar · 2.5 km',
                  '~24 min',
                  '3500 Kz',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVendorCard(
    String name,
    String location,
    String time,
    String price,
  ) => GestureDetector(
    onTap: () => select(name == 'Gas da Maria' ? 0 : 1),
    child: AnimatedContainer(
      duration: motion(context, 200),
      width: 260,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: selected == (name == 'Gas da Maria' ? 0 : 1)
              ? _orange
              : Colors.black12,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFEFEB),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.local_fire_department,
                  color: _orange,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 15,
                    ),
                  ),
                  Text(
                    location,
                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                ],
              ),
            ],
          ),
          const Spacer(),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.access_time, size: 16, color: Colors.orange),
                  const SizedBox(width: 4),
                  Text(
                    time,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
              Text(
                price,
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                  color: _orange,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Toque para escolher',
            style: TextStyle(
              color: Colors.grey,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    ),
  );
}
