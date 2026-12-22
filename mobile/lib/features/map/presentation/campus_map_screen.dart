import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import '../../air_quality/data/air_quality_repository.dart';
import '../../air_quality/domain/campus_zone.dart';

class CampusMapScreen extends ConsumerWidget {
  const CampusMapScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final zonesAsync = ref.watch(zonesStreamProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Live Campus AQI Map')),
      body: zonesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Map error: $err')),
        data: (zones) {
          if (zones.isEmpty) {
            return const Center(child: Text('No zones to display on map.'));
          }

          final center = LatLng(zones.first.lat, zones.first.lng);

          return FlutterMap(
            options: MapOptions(
              initialCenter: center,
              initialZoom: 16.5,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.campusairguard.campus_airguard',
              ),
              MarkerLayer(
                markers: zones.map((zone) {
                  final aqi = zone.latestReading?.aqi ?? 0;
                  final color = zone.latestReading != null
                      ? aqiColor(aqi)
                      : Colors.grey;

                  return Marker(
                    point: LatLng(zone.lat, zone.lng),
                    width: 84,
                    height: 54,
                    child: GestureDetector(
                      onTap: () => _showZoneSheet(context, ref, zone),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: color,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: Colors.white, width: 2),
                              boxShadow: const [
                                BoxShadow(
                                  color: Colors.black26,
                                  blurRadius: 4,
                                  offset: Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Text(
                              zone.latestReading != null ? 'AQI $aqi' : 'OFF',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          Icon(Icons.arrow_drop_down, color: color, size: 18),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showZoneSheet(BuildContext context, WidgetRef ref, CampusZone zone) {
    final r = zone.latestReading;
    showModalBottomSheet(
      context: context,
      builder: (_) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              zone.name,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              r != null
                  ? 'AQI ${r.aqi} (${r.aqiCategory}) • PM2.5: ${r.pm25.toStringAsFixed(1)} ug/m3'
                  : 'No readings yet',
            ),
            const SizedBox(height: 10),
            Text(zoneHealthAdvice(zone), style: const TextStyle(color: Colors.grey)),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () {
                ref.read(selectedZoneIdProvider.notifier).select(zone.id);
                Navigator.pop(context);
              },
              child: const Text('Select Zone for Dashboard'),
            ),
          ],
        ),
      ),
    );
  }
}
