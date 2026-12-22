import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../air_quality/data/air_quality_repository.dart';
import '../../air_quality/domain/campus_zone.dart';
import '../../auth/data/auth_repository.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final zonesAsync = ref.watch(zonesStreamProvider);
    final selectedId = ref.watch(selectedZoneIdProvider);
    final profile = ref.watch(userProfileProvider).value;

    return Scaffold(
      appBar: AppBar(title: const Text('Campus AirGuard')),
      body: zonesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Failed to load zones: $err')),
        data: (zones) {
          if (zones.isEmpty) {
            return const Center(
              child: Text('No campus zones seeded yet.\nRun simulator/seed.py!'),
            );
          }

          final activeZone = zones.firstWhere(
            (z) => z.id == selectedId,
            orElse: () => zones.first,
          );
          final reading = activeZone.latestReading;
          final aqi = reading?.aqi ?? 0;
          final color = aqiColor(aqi);
          final isSubscribed =
              profile?.subscribedZones.contains(activeZone.id) ?? false;

          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(zonesStreamProvider),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (profile != null)
                  Text(
                    'Hi, ${profile.fullName.split(' ').first}',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                const SizedBox(height: 12),

                // Zone selector chips
                SizedBox(
                  height: 42,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: zones.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (_, i) {
                      final z = zones[i];
                      final selected = z.id == activeZone.id;
                      return ChoiceChip(
                        label: Text(z.name),
                        selected: selected,
                        onSelected: (_) =>
                            ref.read(selectedZoneIdProvider.notifier).select(z.id),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),

                // Live AQI Hero Card
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [color, color.withValues(alpha: 0.78)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Chip(
                            label: Text(
                              activeZone.category.toUpperCase(),
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                            ),
                            backgroundColor: Colors.white,
                          ),
                          if (profile != null)
                            IconButton(
                              tooltip: isSubscribed
                                  ? 'Unsubscribe from alerts'
                                  : 'Subscribe to AQI alerts',
                              icon: Icon(
                                isSubscribed
                                    ? Icons.notifications_active
                                    : Icons.notifications_none,
                                color: Colors.white,
                              ),
                              onPressed: () => ref
                                  .read(airQualityRepositoryProvider)
                                  .toggleZoneSubscription(
                                    uid: profile.uid,
                                    zoneId: activeZone.id,
                                    currentSubscribed: profile.subscribedZones,
                                  ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        activeZone.name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            reading != null ? '$aqi' : '--',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 52,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              reading?.aqiCategory ?? 'Offline',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (reading?.updatedAt != null)
                        Text(
                          'Updated ${_formatTime(reading!.updatedAt!)}',
                          style: const TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Health Guidance Banner
                Card(
                  child: ListTile(
                    leading: Icon(Icons.health_and_safety, color: color, size: 30),
                    title: const Text('Campus Health Guidance',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text(zoneHealthAdvice(activeZone)),
                  ),
                ),
                const SizedBox(height: 14),

                // 2x2 Metrics Grid
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.7,
                  children: [
                    _metricCard(
                      'PM2.5',
                      reading != null ? '${reading.pm25.toStringAsFixed(1)} ug/m3' : '--',
                      Icons.grain,
                    ),
                    _metricCard(
                      'CO2',
                      reading?.co2Ppm != null ? '${reading!.co2Ppm} ppm' : 'N/A',
                      Icons.co2,
                    ),
                    _metricCard(
                      'Temperature',
                      reading != null ? '${reading.tempC.toStringAsFixed(1)} C' : '--',
                      Icons.thermostat,
                    ),
                    _metricCard(
                      'Humidity',
                      reading != null ? '${reading.humidity.toStringAsFixed(0)}%' : '--',
                      Icons.water_drop_outlined,
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // Live Trend Chart
                const Text(
                  'Recent AQI Trend',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 18, 18, 12),
                    child: SizedBox(
                      height: 200,
                      child: _AqiTrendChart(zoneId: activeZone.id, color: color),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _metricCard(String label, String value, IconData icon) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(icon, color: const Color(0xFF2E7D32), size: 28),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(color: Colors.grey, fontSize: 12)),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatTime(DateTime dt) {
    final local = dt.toLocal();
    final h = local.hour.toString().padLeft(2, '0');
    final m = local.minute.toString().padLeft(2, '0');
    final s = local.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }
}

class _AqiTrendChart extends ConsumerWidget {
  const _AqiTrendChart({required this.zoneId, required this.color});
  final String zoneId;
  final Color color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final readingsAsync = ref.watch(zoneReadingsProvider(zoneId));

    return readingsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Chart error: $err')),
      data: (readings) {
        if (readings.length < 2) {
          return const Center(
            child: Text('Need at least 2 readings to plot trend.\nKeep simulate.py running!'),
          );
        }

        final spots = [
          for (var i = 0; i < readings.length; i++)
            FlSpot(i.toDouble(), readings[i].aqi.toDouble()),
        ];

        return LineChart(
          LineChartData(
            minY: 0,
            gridData: const FlGridData(show: true, drawVerticalLine: false),
            borderData: FlBorderData(show: false),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              leftTitles: const AxisTitles(
                sideTitles: SideTitles(showTitles: true, reservedSize: 34),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 22,
                  interval: (readings.length / 4).clamp(1, 10).toDouble(),
                  getTitlesWidget: (value, _) {
                    final idx = value.toInt();
                    if (idx < 0 || idx >= readings.length) {
                      return const SizedBox.shrink();
                    }
                    final t = readings[idx].timestamp.toLocal();
                    return Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}',
                        style: const TextStyle(fontSize: 10, color: Colors.grey),
                      ),
                    );
                  },
                ),
              ),
            ),
            lineBarsData: [
              LineChartBarData(
                spots: spots,
                isCurved: true,
                color: color,
                barWidth: 3,
                dotData: FlDotData(show: spots.length <= 12),
                belowBarData: BarAreaData(
                  show: true,
                  color: color.withValues(alpha: 0.15),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}