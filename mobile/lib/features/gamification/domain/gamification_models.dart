import 'package:cloud_firestore/cloud_firestore.dart';

class ChallengeItem {
  final String id;
  final String title;
  final String description;
  final String type; // 'steps' | 'checkin_qr' | 'quiz'
  final int targetValue;
  final int xpReward;
  final double co2ImpactKg;
  final String frequency; // 'daily' | 'weekly' | 'one_time'

  const ChallengeItem({
    required this.id,
    required this.title,
    required this.description,
    required this.type,
    required this.targetValue,
    required this.xpReward,
    required this.co2ImpactKg,
    required this.frequency,
  });

  factory ChallengeItem.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return ChallengeItem(
      id: doc.id,
      title: (d['title'] as String?) ?? doc.id,
      description: (d['description'] as String?) ?? '',
      type: (d['type'] as String?) ?? 'steps',
      targetValue: (d['targetValue'] as num?)?.toInt() ?? 1,
      xpReward: (d['xpReward'] as num?)?.toInt() ?? 50,
      co2ImpactKg: (d['co2ImpactKg'] as num?)?.toDouble() ?? 0.0,
      frequency: (d['frequency'] as String?) ?? 'daily',
    );
  }
}

class ChallengeProgress {
  final String challengeId;
  final bool completed;
  final String periodKey;

  const ChallengeProgress({
    required this.challengeId,
    required this.completed,
    required this.periodKey,
  });

  factory ChallengeProgress.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return ChallengeProgress(
      challengeId: doc.id,
      completed: d['completed'] == true,
      periodKey: (d['periodKey'] as String?) ?? '',
    );
  }
}

class LeaderboardEntry {
  final String uid;
  final String fullName;
  final String department;
  final String hostel;
  final int lifetimeXp;
  final int level;

  const LeaderboardEntry({
    required this.uid,
    required this.fullName,
    required this.department,
    required this.hostel,
    required this.lifetimeXp,
    required this.level,
  });

  factory LeaderboardEntry.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return LeaderboardEntry(
      uid: doc.id,
      fullName: (d['fullName'] as String?) ?? 'Campus Student',
      department: (d['department'] as String?) ?? 'General',
      hostel: (d['hostel'] as String?) ?? 'Day Scholar',
      lifetimeXp: (d['lifetimeXp'] as num?)?.toInt() ?? 0,
      level: (d['level'] as num?)?.toInt() ?? 1,
    );
  }
}

class RewardItem {
  final String id;
  final String title;
  final String description;
  final int xpCost;
  final int stock;
  final String vendorName;

  const RewardItem({
    required this.id,
    required this.title,
    required this.description,
    required this.xpCost,
    required this.stock,
    required this.vendorName,
  });

  factory RewardItem.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return RewardItem(
      id: doc.id,
      title: (d['title'] as String?) ?? doc.id,
      description: (d['description'] as String?) ?? '',
      xpCost: (d['xpCost'] as num?)?.toInt() ?? 0,
      stock: (d['stock'] as num?)?.toInt() ?? 0,
      vendorName: (d['vendorName'] as String?) ?? 'Campus Partner',
    );
  }
}

class RedemptionVoucher {
  final String id;
  final String rewardTitle;
  final String vendorName;
  final String voucherCode;
  final int xpCost;
  final String status; // 'active' | 'used'
  final DateTime createdAt;

  const RedemptionVoucher({
    required this.id,
    required this.rewardTitle,
    required this.vendorName,
    required this.voucherCode,
    required this.xpCost,
    required this.status,
    required this.createdAt,
  });

  factory RedemptionVoucher.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    final ts = d['createdAt'];
    return RedemptionVoucher(
      id: doc.id,
      rewardTitle: (d['rewardTitle'] as String?) ?? 'Campus Reward',
      vendorName: (d['vendorName'] as String?) ?? 'Campus Partner',
      voucherCode: (d['voucherCode'] as String?) ?? '',
      xpCost: (d['xpCost'] as num?)?.toInt() ?? 0,
      status: (d['status'] as String?) ?? 'active',
      createdAt: ts is Timestamp ? ts.toDate() : DateTime.now(),
    );
  }
}

/// Matches backend `getPeriodKey` UTC calculation so UI badges match server checks.
String currentPeriodKey(String frequency) {
  final now = DateTime.now().toUtc();
  final y = now.year.toString();
  final m = now.month.toString().padLeft(2, '0');
  final d = now.day.toString().padLeft(2, '0');

  if (frequency == 'daily') return '$y-$m-$d';
  if (frequency == 'weekly') {
    final weekday = now.weekday; // 1 = Mon .. 7 = Sun
    final thursday = now.add(Duration(days: 4 - weekday));
    final jan1 = DateTime.utc(thursday.year, 1, 1);
    final weekNo = ((thursday.difference(jan1).inDays) ~/ 7) + 1;
    return '${thursday.year}-W${weekNo.toString().padLeft(2, '0')}';
  }
  return 'once';
}