import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../auth/data/auth_repository.dart';
import '../../gamification/data/gamification_repository.dart';
import '../../gamification/domain/gamification_models.dart';

class RewardsHubScreen extends StatelessWidget {
  const RewardsHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Rewards & Leaderboard'),
          bottom: const TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.white,
            tabs: [
              Tab(text: 'Rewards'),
              Tab(text: 'My Vouchers'),
              Tab(text: 'Leaderboard'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _RewardsTab(),
            _VouchersTab(),
            _LeaderboardTab(),
          ],
        ),
      ),
    );
  }
}

class _RewardsTab extends ConsumerStatefulWidget {
  const _RewardsTab();

  @override
  ConsumerState<_RewardsTab> createState() => _RewardsTabState();
}

class _RewardsTabState extends ConsumerState<_RewardsTab> {
  String? _busyRewardId;

  Future<void> _redeem(RewardItem reward) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Redeem ${reward.title}?'),
        content: Text('This will spend ${reward.xpCost} GreenXP.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() => _busyRewardId = reward.id);
    try {
      final res = await ref
          .read(gamificationRepositoryProvider)
          .redeemReward(reward.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Redeemed! Voucher ${res['voucherCode']} added to My Vouchers.',
          ),
        ),
      );
    } on FirebaseFunctionsException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message ?? 'Redemption failed.')),
      );
    } finally {
      if (mounted) setState(() => _busyRewardId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rewardsAsync = ref.watch(rewardsStreamProvider);
    final profile = ref.watch(userProfileProvider).value;

    return rewardsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Error: $err')),
      data: (rewards) {
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (profile != null)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.stars, color: Color(0xFF2E7D32), size: 32),
                  title: const Text('Available Balance'),
                  trailing: Text(
                    '${profile.xp} GreenXP',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF2E7D32),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            ...rewards.map((rw) {
              final canAfford = (profile?.xp ?? 0) >= rw.xpCost && rw.stock > 0;
              final busy = _busyRewardId == rw.id;

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  contentPadding: const EdgeInsets.all(16),
                  leading: CircleAvatar(
                    backgroundColor: Colors.green.shade100,
                    child: const Icon(Icons.card_giftcard, color: Color(0xFF2E7D32)),
                  ),
                  title: Text(rw.title,
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('${rw.xpCost} XP • ${rw.stock} left • ${rw.vendorName}'),
                  trailing: SizedBox(
                    width: 100,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(92, 42),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: (!canAfford || busy) ? null : () => _redeem(rw),
                      child: busy
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white),
                            )
                          : const Text('Redeem'),
                    ),
                  ),
                ),
              );
            }),
          ],
        );
      },
    );
  }
}

class _VouchersTab extends ConsumerWidget {
  const _VouchersTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vouchersAsync = ref.watch(myVouchersStreamProvider);

    return vouchersAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Error: $err')),
      data: (vouchers) {
        if (vouchers.isEmpty) {
          return const Center(
            child: Text('No redeemed vouchers yet.\nEarn GreenXP and redeem a reward!'),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: vouchers.length,
          itemBuilder: (_, i) {
            final v = vouchers[i];
            final active = v.status == 'active';
            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: ListTile(
                leading: Icon(
                  Icons.qr_code_2,
                  size: 36,
                  color: active ? const Color(0xFF2E7D32) : Colors.grey,
                ),
                title: Text(v.rewardTitle,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('${v.vendorName} • Code: ${v.voucherCode}'),
                trailing: Chip(label: Text(v.status.toUpperCase())),
                onTap: () => showDialog(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text(v.rewardTitle),
                    content: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 180,
                          height: 180,
                          child: QrImageView(
                            data: v.voucherCode,
                            version: QrVersions.auto,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          v.voucherCode,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.5,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text('Show this QR to ${v.vendorName}'),
                      ],
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Close'),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _LeaderboardTab extends ConsumerStatefulWidget {
  const _LeaderboardTab();

  @override
  ConsumerState<_LeaderboardTab> createState() => _LeaderboardTabState();
}

class _LeaderboardTabState extends ConsumerState<_LeaderboardTab> {
  String _mode = 'students'; // 'students' | 'departments' | 'hostels'

  @override
  Widget build(BuildContext context) {
    final lbAsync = ref.watch(leaderboardStreamProvider);
    final currentUid = ref.watch(authStateProvider).value?.uid;

    return lbAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Error: $err')),
      data: (entries) {
        final List<({String title, String subtitle, int xp, bool isMe})> rows;

        if (_mode == 'students') {
          rows = entries
              .map((e) => (
                    title: e.fullName,
                    subtitle: '${e.department} • Lv ${e.level}',
                    xp: e.lifetimeXp,
                    isMe: e.uid == currentUid,
                  ))
              .toList();
        } else {
          final grouped = <String, int>{};
          for (final e in entries) {
            final key = _mode == 'departments' ? e.department : e.hostel;
            grouped[key] = (grouped[key] ?? 0) + e.lifetimeXp;
          }
          final sorted = grouped.entries.toList()
            ..sort((a, b) => b.value.compareTo(a.value));
          rows = sorted
              .map((g) => (
                    title: g.key,
                    subtitle: _mode == 'departments' ? 'Department Total' : 'Hostel Total',
                    xp: g.value,
                    isMe: false,
                  ))
              .toList();
        }

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ChoiceChip(
                    label: const Text('Students'),
                    selected: _mode == 'students',
                    onSelected: (_) => setState(() => _mode = 'students'),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('Departments'),
                    selected: _mode == 'departments',
                    onSelected: (_) => setState(() => _mode = 'departments'),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('Hostels'),
                    selected: _mode == 'hostels',
                    onSelected: (_) => setState(() => _mode = 'hostels'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: rows.isEmpty
                  ? const Center(child: Text('Complete a challenge to appear on the board!'))
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: rows.length,
                      itemBuilder: (_, i) {
                        final r = rows[i];
                        return Card(
                          color: r.isMe ? const Color(0xFFE8F5E9) : Colors.white,
                          margin: const EdgeInsets.only(bottom: 10),
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: i < 3
                                  ? const Color(0xFF2E7D32)
                                  : Colors.grey.shade400,
                              child: Text('${i + 1}',
                                  style: const TextStyle(color: Colors.white)),
                            ),
                            title: Text(r.title,
                                style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Text(r.subtitle),
                            trailing: Text(
                              '${r.xp} XP',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF2E7D32),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}