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

class OsmMapWidget extends StatefulWidget {
  final List<OsmMapPin> pins;

  /// Optional subset of pins to keep framed in view (e.g. customer + officer)
  final List<OsmMapPin>? focusPins;
  final List<LatLng> trailPoints;

  /// Optional direct guide line (e.g. officer -> customer)
  final List<LatLng> guideLinePoints;
  final double height;
  final double defaultZoom;
  final double borderRadius;

  const OsmMapWidget({
    super.key,
    required this.pins,
    this.focusPins,
    this.trailPoints = const [],
    this.guideLinePoints = const [],
    this.height = 220,
    this.defaultZoom = 14.5,
    this.borderRadius = 14,
  });

  @override
  State<OsmMapWidget> createState() => _OsmMapWidgetState();
}

class _OsmMapWidgetState extends State<OsmMapWidget> {
  final MapController _mapController = MapController();
  bool _isMapReady = false;

  List<OsmMapPin> get _effectiveFocusPins {
    final fp = widget.focusPins;
    if (fp != null && fp.isNotEmpty) return fp;
    return widget.pins;
  }

  List<LatLng> get _focusPoints => _effectiveFocusPins
      .map((p) => LatLng(p.latitude, p.longitude))
      .toList();

  LatLng get _initialCenter {
    final pts = _focusPoints;
    if (pts.isNotEmpty) {
      return LatLng(
        pts.map((p) => p.latitude).reduce((a, b) => a + b) / pts.length,
        pts.map((p) => p.longitude).reduce((a, b) => a + b) / pts.length,
      );
    }
    return widget.trailPoints.last;
  }

  void _fitFocusPins() {
    if (!_isMapReady) return;
    final pts = _focusPoints;
    if (pts.isEmpty) {
      if (widget.trailPoints.isNotEmpty) {
        _mapController.move(widget.trailPoints.last, widget.defaultZoom);
      }
      return;
    }

    if (pts.length == 1) {
      _mapController.move(pts.first, widget.defaultZoom);
      return;
    }

    // Avoid degenerate zero-area bounds when 2 pins overlap closely
    final bounds = LatLngBounds.fromPoints(pts);
    final latSpan = (bounds.north - bounds.south).abs();
    final lngSpan = (bounds.east - bounds.west).abs();
    if (latSpan < 0.0005 && lngSpan < 0.0005) {
      _mapController.move(bounds.center, widget.defaultZoom);
      return;
    }

    _mapController.fitCamera(
      CameraFit.bounds(
        bounds: bounds,
        padding: const EdgeInsets.all(46),
        maxZoom: 16.0,
      ),
    );
  }

  bool _pinsSignatureChanged(OsmMapWidget oldWidget) {
    final oldPts = oldWidget.focusPins ?? oldWidget.pins;
    final newPts = _effectiveFocusPins;
    if (oldPts.length != newPts.length) return true;
    for (var i = 0; i < newPts.length; i++) {
      if ((oldPts[i].latitude - newPts[i].latitude).abs() > 0.00001 ||
          (oldPts[i].longitude - newPts[i].longitude).abs() > 0.00001) {
        return true;
      }
    }
    return false;
  }

  @override
  void didUpdateWidget(covariant OsmMapWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_pinsSignatureChanged(oldWidget)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fitFocusPins();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.pins.isEmpty && widget.trailPoints.isEmpty) {
      return const SizedBox.shrink();
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.borderRadius),
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: Stack(
          children: [
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: _initialCenter,
                initialZoom: _focusPoints.length > 1 ? 13.0 : widget.defaultZoom,
                onMapReady: () {
                  _isMapReady = true;
                  _fitFocusPins();
                },
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.pinchZoom | InteractiveFlag.drag,
                ),
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.gadaiintira.app',
                ),
                if (widget.guideLinePoints.length >= 2)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: widget.guideLinePoints,
                        strokeWidth: 3,
                        color: const Color(0xFF15803D).withValues(alpha: 0.65),
                        pattern: const StrokePattern.dotted(),
                      ),
                    ],
                  ),
                if (widget.trailPoints.length >= 2)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: widget.trailPoints,
                        strokeWidth: 4,
                        color: const Color(0xFF15803D),
                      ),
                    ],
                  ),
                MarkerLayer(
                  markers: widget.pins.map((pin) {
                    return Marker(
                      point: LatLng(pin.latitude, pin.longitude),
                      width: 116,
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
              right: 8,
              top: 8,
              child: Material(
                color: Colors.white.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(8),
                elevation: 2,
                child: InkWell(
                  onTap: _fitFocusPins,
                  borderRadius: BorderRadius.circular(8),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.center_focus_strong, size: 14, color: Color(0xFF15803D)),
                        SizedBox(width: 4),
                        Text(
                          'Fokus',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF14532D),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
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
