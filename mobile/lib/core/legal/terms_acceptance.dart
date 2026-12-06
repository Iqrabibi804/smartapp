import '../offline/offline_cache.dart';

/// Remembers (on this device) that the person accepted the Terms of Use,
/// so they are only asked once before posting content.
class TermsAcceptance {
  TermsAcceptance._();
  static const _key = 'terms_accepted_v1';

  static bool get isAccepted {
    try {
      return OfflineCache.instance.read(_key) == true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> accept() =>
      OfflineCache.instance.put(_key, true, ttl: const Duration(days: 3650));
}
