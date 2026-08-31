/// Cloudinary image upload configuration.
///
/// Override at build time if needed:
///   --dart-define=CLOUDINARY_CLOUD_NAME=...
///   --dart-define=CLOUDINARY_API_KEY=...
///   --dart-define=CLOUDINARY_API_SECRET=...

class CloudinaryConfig {
  static const String cloudName = String.fromEnvironment(
    'CLOUDINARY_CLOUD_NAME',
    defaultValue: 'dgy7osu7d',
  );

  static const String apiKey = String.fromEnvironment(
    'CLOUDINARY_API_KEY',
    defaultValue: '777728745364643',
  );

  static const String apiSecret = String.fromEnvironment(
    'CLOUDINARY_API_SECRET',
    defaultValue: 'wlcusyT9C7nAkjlA_SLT8tMzqhU',
  );

  static bool get isConfigured =>
      cloudName.isNotEmpty && apiKey.isNotEmpty && apiSecret.isNotEmpty;

  static String? validateConfig() {
    if (cloudName.isEmpty) {
      return 'Cloudinary cloud name is not configured.';
    }
    if (apiKey.isEmpty) {
      return 'Cloudinary API key is not configured.';
    }
    if (apiSecret.isEmpty) {
      return 'Cloudinary API secret is not configured.';
    }
    return null;
  }
}
