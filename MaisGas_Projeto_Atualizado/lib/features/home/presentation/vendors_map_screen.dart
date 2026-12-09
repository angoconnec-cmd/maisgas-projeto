import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/geo/namibe_region.dart';
import '../../../core/services/supabase_data_service.dart';
import '../../../shared/widgets/dark_map_basemap.dart';
import '../../../shared/widgets/namibe_map.dart';

class VendorsMapScreen extends StatefulWidget {
  const VendorsMapScreen({super.key});
  @override
  State<VendorsMapScreen> createState() => _VendorsMapScreenState();
}

class _VendorsMapScreenState extends State<VendorsMapScreen> {
  final _map = MapController();
  final _service = SupabaseDataService.instance;
  Timer? _timer;
  LatLng? _user;
  List<Map<String, dynamic>> _drivers = [];
  String? _message;
  bool _loading = true;
  static const _orange = Color(0xFFFF6D00);
  @override
  void initState() {
    super.initState();
    _locate();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _map.dispose();
    super.dispose();
  }

  Future<void> _locate() async {
    _timer?.cancel();
    setState(() {
      _loading = true;
      _message = null;
      _user = null;
      _drivers = [];
    });
    if (!await Geolocator.isLocationServiceEnabled()) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _message = 'Ative o GPS do telefone para mostrar a sua posição.';
      });
      return;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied)
      permission = await Geolocator.requestPermission();
    if (!mounted) return;
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      setState(() {
        _loading = false;
        _message =
            'Permissão de localização recusada. Pode ativá-la nas definições.';
      });
      return;
    }
    try {
      final p = await Geolocator.getCurrentPosition();
      if (!mounted) return;
      final point = LatLng(p.latitude, p.longitude);
      if (!NamibeRegion.contains(point)) {
        _map.move(NamibeRegion.city, 14);
        setState(() {
          _loading = false;
          _message =
              'A sua posição está fora do Namibe. O mapa mostra apenas a província do Namibe.';
        });
        return;
      }
      _user = point;
      _map.move(point, 14);
      await _loadDrivers();
      if (!mounted) return;
      _timer?.cancel();
      _timer = Timer.periodic(
        const Duration(seconds: 30),
        (_) => _loadDrivers(),
      );
      if (mounted) setState(() => _loading = false);
    } catch (_) {
      if (mounted)
        setState(() {
          _loading = false;
          _message = 'Não foi possível obter a localização.';
        });
    }
  }

  Future<void> _loadDrivers() async {
    final p = _user;
    if (p == null) return;
    try {
      final rows = await _service.fetchOnlineDrivers(
        latitude: p.latitude,
        longitude: p.longitude,
      );
      if (mounted && identical(p, _user)) {
        setState(
          () => _drivers = rows.where((driver) {
            final latitude = driver['latitude'];
            final longitude = driver['longitude'];
            return latitude is num &&
                longitude is num &&
                NamibeRegion.contains(
                  LatLng(latitude.toDouble(), longitude.toDouble()),
                );
          }).toList(),
        );
      }
    } catch (_) {
      if (mounted && identical(p, _user) && _drivers.isEmpty)
        setState(
          () => _message = 'Não foi possível carregar entregadores online.',
        );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Stack(
      children: [
        NamibeMap(
          controller: _map,
          zoom: 13.2,
          layers: [
            MarkerLayer(
              markers: [
                if (_user != null)
                  Marker(
                    point: _user!,
                    width: 24,
                    height: 24,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.blue,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 3),
                      ),
                    ),
                  ),
                ..._drivers.map(
                  (d) => Marker(
                    point: LatLng(
                      (d['latitude'] as num).toDouble(),
                      (d['longitude'] as num).toDouble(),
                    ),
                    width: 46,
                    height: 46,
                    child: const Icon(
                      Icons.two_wheeler,
                      color: _orange,
                      size: 38,
                    ),
                  ),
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
              icon: const Icon(Icons.arrow_back),
              onPressed: () => Navigator.pop(context),
            ),
          ),
        ),
        Positioned(
          top: 50,
          left: 80,
          right: 20,
          child: Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(30),
            elevation: 4,
            child: InkWell(
              onTap: _loading ? null : _locate,
              borderRadius: BorderRadius.circular(30),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    Icon(Icons.location_on, color: _orange),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'A sua localização',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    Icon(Icons.my_location, color: _orange),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (_message != null)
          Positioned(
            top: 115,
            left: 20,
            right: 20,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(_message!),
              ),
            ),
          ),
        if (_loading)
          const Positioned(
            top: 120,
            left: 0,
            right: 0,
            child: Center(child: CircularProgressIndicator()),
          ),
        Positioned(bottom: 0, left: 0, right: 0, child: _panel()),
        const Positioned(bottom: 292, right: 16, child: DarkMapAttribution()),
      ],
    ),
  );
  Widget _panel() => Container(
    height: 220,
    padding: const EdgeInsets.all(24),
    decoration: const BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(child: Container(width: 40, height: 4, color: Colors.grey)),
        const SizedBox(height: 16),
        Text(
          '${_drivers.length} entregadores disponíveis',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: _drivers.isEmpty
              ? const Center(
                  child: Text(
                    'Ainda não há entregadores online nesta zona.',
                    style: TextStyle(color: Colors.grey),
                  ),
                )
              : ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _drivers.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (_, i) {
                    final d = _drivers[i];
                    return SizedBox(
                      width: 240,
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.two_wheeler, color: _orange),
                              Text(
                                d['display_name'] as String? ?? 'Entregador',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                'Última atualização: ${_age(d['updated_at'])}',
                                style: const TextStyle(
                                  color: Colors.grey,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    ),
  );
  String _age(dynamic raw) {
    final d = DateTime.tryParse('$raw')?.toLocal();
    if (d == null) return 'desconhecida';
    final s = DateTime.now().difference(d).inSeconds;
    return s < 60 ? 'agora' : 'há ${s ~/ 60} min';
  }
}
