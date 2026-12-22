import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/campus_zone.dart';

final airQualityRepositoryProvider = Provider<AirQualityRepository>((ref) {
  return AirQualityRepository(FirebaseFirestore.instance);
});

final zonesStreamProvider = StreamProvider<List<CampusZone>>((ref) {
  return ref.watch(airQualityRepositoryProvider).watchZones();
});

class SelectedZoneNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String zoneId) => state = zoneId;
}

final selectedZoneIdProvider =
    NotifierProvider<SelectedZoneNotifier, String?>(SelectedZoneNotifier.new);

final zoneReadingsProvider =
    StreamProvider.family<List<AqiReading>, String>((ref, zoneId) {
  return ref.watch(airQualityRepositoryProvider).watchRecentReadings(zoneId);
});

class AirQualityRepository {
  AirQualityRepository(this._firestore);
  final FirebaseFirestore _firestore;

  Stream<List<CampusZone>> watchZones() {
    return _firestore.collection('zones').snapshots().map(
          (snap) => snap.docs.map(CampusZone.fromFirestore).toList(),
        );
  }

  Stream<List<AqiReading>> watchRecentReadings(String zoneId) {
    return _firestore
        .collection('zones')
        .doc(zoneId)
        .collection('readings')
        .orderBy('timestamp', descending: true)
        .limit(20)
        .snapshots()
        .map((snap) {
      final list = snap.docs.map(AqiReading.fromFirestore).toList();
      // Reverse to chronological left-to-right order for charts
      return list.reversed.toList();
    });
  }

  Future<void> toggleZoneSubscription({
    required String uid,
    required String zoneId,
    required List<String> currentSubscribed,
  }) async {
    final updated = List<String>.from(currentSubscribed);
    if (updated.contains(zoneId)) {
      updated.remove(zoneId);
    } else if (updated.length < 20) {
      updated.add(zoneId);
    }
    await _firestore.collection('users').doc(uid).update({
      'subscribedZones': updated,
    });
  }
}
