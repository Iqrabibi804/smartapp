import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/design_tokens.dart';
import '../../reviews/services/blocked_users_provider.dart';

class BlockedUsersScreen extends ConsumerWidget {
  const BlockedUsersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final blocked = ref.watch(blockedUsersProvider);
    final entries = blocked.entries.entries.toList();
    return Scaffold(
      backgroundColor: AppTokens.dashboardBg,
      appBar: AppBar(title: const Text('Blocked users')),
      body: entries.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'You have not blocked anyone. Blocked users\' reviews are hidden from you.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15),
                ),
              ),
            )
          : ListView.separated(
              itemCount: entries.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final e = entries[i];
                return ListTile(
                  title: Text(e.value.isEmpty ? 'User' : e.value),
                  trailing: TextButton(
                    onPressed: () => ref.read(blockedUsersProvider.notifier).unblock(e.key),
                    child: const Text('Unblock'),
                  ),
                );
              },
            ),
    );
  }
}
