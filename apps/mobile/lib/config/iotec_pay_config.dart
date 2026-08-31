/// ioTec Pay Configuration
///
/// Set at build time via --dart-define (see scripts/build_sandbox_apk.sh).

class IoTecPayConfig {
  static const String clientId = String.fromEnvironment(
    'IOTEC_CLIENT_ID',
    defaultValue: '',
  );
  static const String clientSecret = String.fromEnvironment(
    'IOTEC_CLIENT_SECRET',
    defaultValue: '',
  );
  static const String grantType = 'client_credentials';

  /// Optional OAuth scope. Live `pay-*` clients usually need **no** scope.
  /// Only set if IoTec gave you one, e.g. `--dart-define=IOTEC_AUTH_SCOPE=payments`
  static const String authScope = String.fromEnvironment(
    'IOTEC_AUTH_SCOPE',
    defaultValue: '',
  );

  static const String _walletId = String.fromEnvironment(
    'IOTEC_WALLET_ID',
    defaultValue: '',
  );

  /// Sandbox mode for testing. Live builds leave this false.
  static const bool useSandbox = bool.fromEnvironment(
    'IOTEC_USE_SANDBOX',
    defaultValue: false,
  );

  /// Simulated test phone from ioTec (collections/disbursements).
  static const String testPhone = String.fromEnvironment(
    'IOTEC_TEST_PHONE',
    defaultValue: '0111777777',
  );

  static const String authUrl = 'https://id.iotec.io/connect/token';
  static const String baseUrl = 'https://pay.iotec.io/api';

  static String get walletId => _walletId;

  static String? validateConfig() {
    if (clientId.isEmpty) {
      return 'IoTec Pay clientId is not configured. Set IOTEC_CLIENT_ID via --dart-define.';
    }
    if (clientSecret.isEmpty) {
      return 'IoTec Pay clientSecret is not configured. Set IOTEC_CLIENT_SECRET via --dart-define.';
    }
    if (_walletId.isEmpty) {
      return 'IoTec Pay walletId is not configured. Set IOTEC_WALLET_ID via --dart-define.';
    }
    return null;
  }
}
