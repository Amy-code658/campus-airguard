import 'package:cloud_firestore/cloud_firestore.dart';

class UserProfile {
  final String uid;
  final String fullName;
  final String email;
  final String department;
  final String hostel;
  final int xp;
  final int level;
  final double co2SavedKg;
  final int currentStreak;
  final List<String> badges;
  final List<String> subscribedZones;
  final String role;

  const UserProfile({
    required this.uid,
    required this.fullName,
    required this.email,
    required this.department,
    required this.hostel,
    required this.xp,
    required this.level,
    required this.co2SavedKg,
    required this.currentStreak,
    required this.badges,
    required this.subscribedZones,
    required this.role,
  });

  factory UserProfile.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? {};
    return UserProfile(
      uid: doc.id,
      fullName: (data['fullName'] as String?) ?? 'Campus Student',
      email: (data['email'] as String?) ?? '',
      department: (data['department'] as String?) ?? 'General',
      hostel: (data['hostel'] as String?) ?? 'Day Scholar',
      xp: (data['xp'] as num?)?.toInt() ?? 0,
      level: (data['level'] as num?)?.toInt() ?? 1,
      co2SavedKg: (data['co2SavedKg'] as num?)?.toDouble() ?? 0.0,
      currentStreak: (data['currentStreak'] as num?)?.toInt() ?? 0,
      badges: List<String>.from(data['badges'] ?? const []),
      subscribedZones: List<String>.from(data['subscribedZones'] ?? const []),
      role: (data['role'] as String?) ?? 'student',
    );
  }
}