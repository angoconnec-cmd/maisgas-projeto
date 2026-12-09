import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../../core/geo/namibe_region.dart';
import 'dark_map_basemap.dart';

/// One viewport for every map in the app. The bounds limit camera travel;
/// the outline clips the tiles and overlays, including along the coast/border.
class NamibeMap extends StatelessWidget {
  const NamibeMap({
    super.key,
    required this.controller,
    this.center,
    this.zoom = 14,
    this.onMapReady,
    this.onPointTap,
    this.showTiles = true,
    this.layers = const [],
  });

  final MapController controller;
  final LatLng? center;
  final double zoom;
  final VoidCallback? onMapReady;
  final ValueChanged<LatLng>? onPointTap;
  final bool showTiles;
  final List<Widget> layers;

  static const outside = Color(0xFF101827);

  @override
  Widget build(BuildContext context) => FlutterMap(
    mapController: controller,
    options: MapOptions(
      initialCenter: NamibeRegion.onlyInside(center) ?? NamibeRegion.city,
      initialZoom: zoom,
      minZoom: NamibeRegion.minZoom,
      maxZoom: NamibeRegion.maxZoom,
      backgroundColor: outside,
      cameraConstraint: CameraConstraint.containCenter(
        bounds: NamibeRegion.bounds,
      ),
      interactionOptions: const InteractionOptions(
        flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
      ),
      onMapReady: onMapReady,
      onTap: onPointTap == null ? null : (_, point) => onPointTap!(point),
    ),
    children: [
      Builder(
        builder: (context) => ClipPath(
          clipper: _NamibeClipper(MapCamera.of(context)),
          child: ColoredBox(
            color: DarkMapBasemap.background,
            child: Stack(
              fit: StackFit.expand,
              children: [
                DarkMapBasemap(showTiles: showTiles),
                ...layers,
              ],
            ),
          ),
        ),
      ),
    ],
  );
}

class _NamibeClipper extends CustomClipper<Path> {
  const _NamibeClipper(this.camera);

  final MapCamera camera;

  @override
  Path getClip(Size size) => NamibeRegion.viewportPath(camera);

  @override
  bool shouldReclip(_NamibeClipper oldClipper) => camera != oldClipper.camera;
}
