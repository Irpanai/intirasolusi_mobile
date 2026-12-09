import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

class OsmMapPin {
  final double latitude;
  final double longitude;
  final String label;
  final IconData icon;
  final Color color;

  const OsmMapPin({
    required this.latitude,
    required this.longitude,
    required this.label,
    required this.icon,
    required this.color,
  });
}

class OsmMapWidget extends StatelessWidget {
  final List<OsmMapPin> pins;
  final List<LatLng> trailPoints;
  final double height;
  final double defaultZoom;
  final double borderRadius;

  const OsmMapWidget({
    super.key,
    required this.pins,
    this.trailPoints = const [],
    this.height = 220,
    this.defaultZoom = 14.5,
    this.borderRadius = 14,
  });

  @override
  Widget build(BuildContext context) {
    if (pins.isEmpty && trailPoints.isEmpty) {
      return const SizedBox.shrink();
    }

    final LatLng center = pins.isNotEmpty
        ? LatLng(
            pins.map((p) => p.latitude).reduce((a, b) => a + b) / pins.length,
            pins.map((p) => p.longitude).reduce((a, b) => a + b) / pins.length,
          )
        : trailPoints.last;

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: Stack(
          children: [
            FlutterMap(
              options: MapOptions(
                initialCenter: center,
                initialZoom: pins.length > 1 ? 13.0 : defaultZoom,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.pinchZoom | InteractiveFlag.drag,
                ),
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.gadaiintira.app',
                ),
                if (trailPoints.length >= 2)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: trailPoints,
                        strokeWidth: 4,
                        color: const Color(0xFF15803D),
                      ),
                    ],
                  ),
                MarkerLayer(
                  markers: pins.map((pin) {
                    return Marker(
                      point: LatLng(pin.latitude, pin.longitude),
                      width: 110,
                      height: 62,
                      alignment: Alignment.topCenter,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(6),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.16),
                                  blurRadius: 4,
                                ),
                              ],
                            ),
                            child: Text(
                              pin.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: pin.color,
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Container(
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              color: pin.color,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.2),
                                  blurRadius: 4,
                                ),
                              ],
                            ),
                            child: Icon(pin.icon, size: 15, color: Colors.white),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
            Positioned(
              right: 6,
              bottom: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  '© OpenStreetMap',
                  style: TextStyle(fontSize: 9, color: Colors.black54),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
