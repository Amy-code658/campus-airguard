import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../auth/data/auth_repository.dart';
import '../domain/gamification_models.dart';

final gamificationRepositoryProvider = Provider<GamificationRepository>((ref) {
  return GamificationRepository(
    FirebaseFirestore.instance,
    FirebaseFunctions.instance,
  );
});

final challengesStreamProvider = StreamProvider<List<ChallengeItem>>((ref) {
  return ref.watch(gamificationRepositoryProvider).watchChallenges();
});

final challengeProgressStreamProvider =
    StreamProvider<Map<String, ChallengeProgress>>((ref) {
  final user = ref.watch(authStateProvider).value;
  if (user == null) return Stream.value({});
  return ref.watch(gamificationRepositoryProvider).watchProgress(user.uid);
});

final leaderboardStreamProvider = StreamProvider<List<LeaderboardEntry>>((ref) {
  return ref.watch(gamificationRepositoryProvider).watchLeaderboard();
});

final rewardsStreamProvider = StreamProvider<List<RewardItem>>((ref) {
  return ref.watch(gamificationRepositoryProvider).watchRewards();
});

final myVouchersStreamProvider = StreamProvider<List<RedemptionVoucher>>((ref) {
  final user = ref.watch(authStateProvider).value;
  if (user == null) return Stream.value([]);
  return ref.watch(gamificationRepositoryProvider).watchMyVouchers(user.uid);
});

class GamificationRepository {
  GamificationRepository(this._firestore, this._functions);

  final FirebaseFirestore _firestore;
  final FirebaseFunctions _functions;

  Stream<List<ChallengeItem>> watchChallenges() {
    return _firestore
        .collection('challenges')
        .where('active', isEqualTo: true)
        .snapshots()
        .map((snap) => snap.docs.map(ChallengeItem.fromFirestore).toList());
  }

  Stream<Map<String, ChallengeProgress>> watchProgress(String uid) {
    return _firestore
        .collection('users')
        .doc(uid)
        .collection('challengeProgress')
        .snapshots()
        .map((snap) {
      final map = <String, ChallengeProgress>{};
      for (final doc in snap.docs) {
        final item = ChallengeProgress.fromFirestore(doc);
        map[item.challengeId] = item;
      }
      return map;
    });
  }

  Stream<List<LeaderboardEntry>> watchLeaderboard() {
    return _firestore
        .collection('leaderboardEntries')
        .orderBy('lifetimeXp', descending: true)
        .limit(50)
        .snapshots()
        .map((snap) => snap.docs.map(LeaderboardEntry.fromFirestore).toList());
  }

  Stream<List<RewardItem>> watchRewards() {
    return _firestore
        .collection('rewards')
        .where('active', isEqualTo: true)
        .snapshots()
        .map((snap) => snap.docs.map(RewardItem.fromFirestore).toList());
  }

  Stream<List<RedemptionVoucher>> watchMyVouchers(String uid) {
    return _firestore
        .collection('redemptions')
        .where('uid', isEqualTo: uid)
        .snapshots()
        .map((snap) {
      final list = snap.docs.map(RedemptionVoucher.fromFirestore).toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  Future<Map<String, dynamic>> claimChallenge(String challengeId) async {
    final callable = _functions.httpsCallable('claimChallenge');
    final resp = await callable.call<Map<String, dynamic>>({
      'challengeId': challengeId,
    });
    return resp.data;
  }

  Future<Map<String, dynamic>> redeemReward(String rewardId) async {
    final callable = _functions.httpsCallable('redeemReward');
    final resp = await callable.call<Map<String, dynamic>>({
      'rewardId': rewardId,
    });
    return resp.data;
  }
}