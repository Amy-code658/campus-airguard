import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../auth/data/auth_repository.dart';
import '../../gamification/data/gamification_repository.dart';
import '../../gamification/domain/gamification_models.dart';

class ChallengesScreen extends ConsumerStatefulWidget {
  const ChallengesScreen({super.key});

  @override
  ConsumerState<ChallengesScreen> createState() => _ChallengesScreenState();
}

class _ChallengesScreenState extends ConsumerState<ChallengesScreen> {
  String? _busyChallengeId;

  IconData _iconForType(String type) {
    switch (type) {
      case 'checkin_qr':
        return Icons.qr_code_scanner;
      case 'quiz':
        return Icons.quiz_outlined;
      default:
        return Icons.directions_walk;
    }
  }

  Future<void> _handleChallengeTap(ChallengeItem challenge) async {
    if (challenge.type == 'quiz') {
      final passed = await _showQuizDialog(context);
      if (passed != true) return;
    } else if (challenge.type == 'checkin_qr') {
      final confirmed = await _showStationCheckInDialog(context, challenge);
      if (confirmed != true) return;
    }

    setState(() => _busyChallengeId = challenge.id);
    try {
      final res = await ref
          .read(gamificationRepositoryProvider)
          .claimChallenge(challenge.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Earned +${res['xpAwarded']} GreenXP! (Level ${res['newLevel']})',
          ),
        ),
      );
    } on FirebaseFunctionsException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message ?? 'Could not claim challenge.')),
      );
    } finally {
      if (mounted) setState(() => _busyChallengeId = null);
    }
  }

  Future<bool?> _showQuizDialog(BuildContext context) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Weekly Clean-Air Quiz'),
        content: const Text(
          'Which indoor gas builds up in crowded classrooms and causes drowsiness?',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx, false);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Not quite—try CO2!')),
              );
            },
            child: const Text('Oxygen (O2)'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Carbon Dioxide (CO2)'),
          ),
        ],
      ),
    );
  }

  Future<bool?> _showStationCheckInDialog(
    BuildContext context,
    ChallengeItem challenge,
  ) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(challenge.title),
        content: const Text(
          'In production on Android, this opens the camera QR scanner at the campus station.\n\nTap "Verify Check-In" to simulate scanning a valid station QR.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Verify Check-In'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final challengesAsync = ref.watch(challengesStreamProvider);
    final progressMap = ref.watch(challengeProgressStreamProvider).value ?? {};
    final profile = ref.watch(userProfileProvider).value;

    return Scaffold(
      appBar: AppBar(title: const Text('Eco Challenges')),
      body: challengesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Error: $err')),
        data: (challenges) {
          if (challenges.isEmpty) {
            return const Center(child: Text('No active challenges found.'));
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (profile != null)
                Card(
                  color: const Color(0xFF2E7D32),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Your Eco Impact',
                                style: TextStyle(color: Colors.white70)),
                            const SizedBox(height: 4),
                            Text(
                              '${profile.xp} GreenXP • Level ${profile.level}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        Chip(
                          label: Text('${profile.co2SavedKg.toStringAsFixed(1)} kg CO2'),
                          backgroundColor: Colors.white,
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 14),
              ...challenges.map((ch) {
                final prog = progressMap[ch.id];
                final period = currentPeriodKey(ch.frequency);
                final claimed =
                    prog != null && prog.completed && prog.periodKey == period;
                final busy = _busyChallengeId == ch.id;

                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 26,
                          backgroundColor: Colors.green.shade100,
                          child: Icon(_iconForType(ch.type),
                              color: const Color(0xFF2E7D32)),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(ch.title,
                                  style: const TextStyle(
                                      fontSize: 16, fontWeight: FontWeight.bold)),
                              const SizedBox(height: 4),
                              Text(ch.description,
                                  style: const TextStyle(
                                      color: Colors.grey, fontSize: 13)),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                children: [
                                  Chip(label: Text('+${ch.xpReward} XP')),
                                  Chip(label: Text(ch.frequency.toUpperCase())),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 96,
                          child: claimed
                              ? const Chip(
                                  label: Text('Done'),
                                  backgroundColor: Color(0xFFE8F5E9),
                                )
                              : ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    minimumSize: const Size(88, 42),
                                    padding: const EdgeInsets.symmetric(horizontal: 8),
                                  ),
                                  onPressed: busy ? null : () => _handleChallengeTap(ch),
                                  child: busy
                                      ? const SizedBox(
                                          height: 18,
                                          width: 18,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2, color: Colors.white),
                                        )
                                      : const Text('Claim'),
                                ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          );
        },
      ),
    );
  }
}