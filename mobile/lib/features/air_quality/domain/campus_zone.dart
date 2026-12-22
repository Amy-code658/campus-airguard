import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class LatestReading {
  final double pm25;
  final double pm10;
  final int? co2Ppm;
  final int? vocIndex;
  final double tempC;
  final double humidity;
  final int aqi;
  final String aqiCategory;
  final DateTime? updatedAt;

  const LatestReading({
    required this.pm25,
    required this.pm10,
    required this.co2Ppm,
    required this.vocIndex,
    required this.tempC,
    required this.humidity,
    required this.aqi,
    required this.aqiCategory,
    required this.updatedAt,
  });

  factory LatestReading.fromMap(Map<String, dynamic> map) {
    final ts = map['updatedAt'];
    return LatestReading(
      pm25: (map['pm25'] as num?)?.toDouble() ?? 0,
      pm10: (map['pm10'] as num?)?.toDouble() ?? 0,
      co2Ppm: (map['co2Ppm'] as num?)?.toInt(),
      vocIndex: (map['vocIndex'] as num?)?.toInt(),
      tempC: (map['tempC'] as num?)?.toDouble() ?? 0,
      humidity: (map['humidity'] as num?)?.toDouble() ?? 0,
      aqi: (map['aqi'] as num?)?.toInt() ?? 0,
      aqiCategory: (map['aqiCategory'] as String?) ?? 'Unknown',
      updatedAt: ts is Timestamp ? ts.toDate() : null,
    );
  }
}

class AqiReading {
  final int aqi;
  final double pm25;
  final int? co2Ppm;
  final DateTime timestamp;

  const AqiReading({
    required this.aqi,
    required this.pm25,
    required this.co2Ppm,
    required this.timestamp,
  });

  factory AqiReading.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? {};
    final ts = data['timestamp'];
    return AqiReading(
      aqi: (data['aqi'] as num?)?.toInt() ?? 0,
      pm25: (data['pm25'] as num?)?.toDouble() ?? 0,
      co2Ppm: (data['co2Ppm'] as num?)?.toInt(),
      timestamp: ts is Timestamp ? ts.toDate() : DateTime.now(),
    );
  }
}

class CampusZone {
  final String id;
  final String name;
  final String category; // 'outdoor' | 'indoor'
  final double lat;
  final double lng;
  final String status;
  final LatestReading? latestReading;

  const CampusZone({
    required this.id,
    required this.name,
    required this.category,
    required this.lat,
    required this.lng,
    required this.status,
    required this.latestReading,
  });

  factory CampusZone.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? {};
    final latestMap = data['latestReading'];
    return CampusZone(
      id: doc.id,
      name: (data['name'] as String?) ?? doc.id,
      category: (data['category'] as String?) ?? 'outdoor',
      lat: (data['lat'] as num?)?.toDouble() ?? 12.9718,
      lng: (data['lng'] as num?)?.toDouble() ?? 77.5946,
      status: (data['status'] as String?) ?? 'offline',
      latestReading: latestMap is Map<String, dynamic>
          ? LatestReading.fromMap(latestMap)
          : null,
    );
  }
}
Color aqiColor(int aqi) {
  if (aqi <= 50) return const Color(0xFF2E7D32); // Good - Green
  if (aqi <= 100) return const Color(0xFFF9A825); // Moderate - Amber
  if (aqi <= 150) return const Color(0xFFEF6C00); // Sensitive - Orange
  if (aqi <= 200) return const Color(0xFFD32F2F); // Unhealthy - Red
  return const Color(0xFF6A1B9A); // Very Unhealthy+ - Purple
}
String zoneHealthAdvice(CampusZone zone) {
  final r = zone.latestReading;
  if (r == null) return 'Waiting for first sensor reading from this zone...';
  if (zone.category == 'indoor' && (r.co2Ppm ?? 0) >= 1000) {
    return 'High indoor CO2 (${r.co2Ppm} ppm). Open windows or improve ventilation.';
  }
  if (r.aqi <= 50) {
    return 'Air quality is clean! Ideal time for walking or cycling around ${zone.name}.';
  }
  if (r.aqi <= 100) {
    return 'Air quality is acceptable. Sensitive individuals should monitor symptoms.';
  }
  return 'Elevated pollution (${r.aqiCategory}). Avoid prolonged outdoor exertion near ${zone.name}.';
}
