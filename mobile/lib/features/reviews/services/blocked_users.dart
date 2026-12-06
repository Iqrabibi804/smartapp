/// Immutable set of users the current person has blocked on this device.
/// Blocked users' reviews are hidden from that person (Google Play UGC policy
/// requires a way to block abusive users). Pure Dart so it is unit tested.
class BlockedUsers {
  const BlockedUsers([Map<String, String> byId = const {}]) : _byId = byId;

  final Map<String, String> _byId;

  int get length => _byId.length;
  bool get isEmpty => _byId.isEmpty;
  bool isBlocked(String userId) => _byId.containsKey(userId);

  /// id -> display name (kept so the "Blocked users" list can show names).
  Map<String, String> get entries => Map.unmodifiable(_byId);

  BlockedUsers block(String userId, String displayName) {
    if (userId.isEmpty) return this;
    return BlockedUsers({..._byId, userId: displayName});
  }

  BlockedUsers unblock(String userId) {
    if (!_byId.containsKey(userId)) return this;
    return BlockedUsers(Map.of(_byId)..remove(userId));
  }

  /// Items written by blocked users removed; order preserved.
  List<T> hideBlocked<T>(Iterable<T> items, String Function(T) userIdOf) =>
      items.where((i) => !isBlocked(userIdOf(i))).toList();

  Map<String, String> toJson() => Map.of(_byId);

  /// Tolerant: ignores anything that is not a string->string map.
  factory BlockedUsers.fromJson(Object? raw) {
    if (raw is! Map) return const BlockedUsers();
    final out = <String, String>{};
    raw.forEach((k, v) {
      if (k is String && v is String && k.isNotEmpty) out[k] = v;
    });
    return BlockedUsers(out);
  }
}
