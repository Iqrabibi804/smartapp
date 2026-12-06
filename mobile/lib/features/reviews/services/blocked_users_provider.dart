import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/offline/offline_cache.dart';
import 'blocked_users.dart';

/// Persists the block list on the device (survives restarts, ~10 years).
class BlockedUsersNotifier extends StateNotifier<BlockedUsers> {
  BlockedUsersNotifier() : super(_load());

  static const _key = 'blocked_users_v1';

  static BlockedUsers _load() {
    try {
      return BlockedUsers.fromJson(OfflineCache.instance.read(_key));
    } catch (_) {
      return const BlockedUsers();
    }
  }

  Future<void> _save() =>
      OfflineCache.instance.put(_key, state.toJson(), ttl: const Duration(days: 3650));

  Future<void> block(String userId, String displayName) async {
    state = state.block(userId, displayName);
    await _save();
  }

  Future<void> unblock(String userId) async {
    state = state.unblock(userId);
    await _save();
  }
}

final blockedUsersProvider =
    StateNotifierProvider<BlockedUsersNotifier, BlockedUsers>((ref) => BlockedUsersNotifier());
