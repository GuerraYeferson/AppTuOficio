class ApiConfig {
  // Override with --dart-define=API_BASE_URL=... for another device or network.
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://192.168.18.137:8000/api',
  );
}