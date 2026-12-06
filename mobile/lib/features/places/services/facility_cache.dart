class FacilityCacheEntry {
  const FacilityCacheEntry(this.items, {this.savedAt});
  final List<Map<String, dynamic>> items;
  final DateTime? savedAt;
}

/// Storage abstraction over OfflineCache so the engine is testable.
abstract class FacilityCacheStore {
  FacilityCacheEntry? read(String key);
  Future<void> write(String key, List<Map<String, dynamic>> items, Duration ttl);
  void reportOnline();
  void reportOffline();
}
