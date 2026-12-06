/// Centralized API configuration. Never hardcode secrets here — only
/// the base URL, which is not sensitive. Pass real API keys (Maps, AI, etc.)
/// via --dart-define at build time, or through native platform config
/// (e.g. AndroidManifest meta-data) — never committed to source.
/// True in release builds (same value as Flutter's kReleaseMode, but usable
/// from plain Dart so it stays unit-testable).
const bool _isRelease = bool.fromEnvironment('dart.vm.product');

class ApiConstants {
  ApiConstants._();

  // Overridable at build time:
  // flutter run --dart-define=API_BASE_URL=https://your-backend.example.com/api
  //
  // Debug builds default to the Android emulator's host loopback. RELEASE
  // builds have NO default: a phone can never reach 10.0.2.2, and plain http
  // is blocked on modern Android. Without --dart-define=API_BASE_URL the app
  // runs in offline mode and online-only features explain why they are
  // unavailable (see friendlyErrorMessage).
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: _isRelease ? '' : 'http://10.0.2.2:5000/api',
  );

  /// Contact shown in Privacy/Terms and Settings.
  /// flutter build appbundle --dart-define=SUPPORT_EMAIL=you@example.com
  static const String supportEmail = String.fromEnvironment('SUPPORT_EMAIL');

  static bool get isBackendConfigured => baseUrl.trim().isNotEmpty;

  /// Server origin (the API base without its trailing /api).
  static String originOf(String base) {
    var b = base.trim();
    while (b.endsWith('/')) {
      b = b.substring(0, b.length - 1);
    }
    if (b.endsWith('/api')) b = b.substring(0, b.length - 4);
    return b;
  }

  /// Public web pages served by the backend (/legal/privacy, /legal/terms,
  /// /legal/delete-account). Null when no backend is configured.
  static String? legalUrl(String page) =>
      isBackendConfigured ? '${originOf(baseUrl)}/legal/$page' : null;

  static const String register = '/auth/register';
  static const String login = '/auth/login';
  static const String me = '/auth/me'; // GET profile, DELETE account
  static const String places = '/places';

  static const String secureStorageTokenKey = 'smartmap_auth_token';
}
