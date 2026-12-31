enum Environment { dev, staging, prod }

class EnvironmentConfig {
  static const Environment currentEnvironment = Environment.prod;

  static const String appName = 'OrderBhojan';
  static const String assistantBrandName = 'OrderBhojan Assistant';
  static const String voiceAssistantBrandName = 'OrderBhojan Voice Assistant';
  static const String aiTechnologyAttribution =
      'Powered by Saarvamm Indic Voice AI';

  // Production Firebase Project Configuration
  static const String firebaseProjectId = 'bhojanos-prod';
  static const String firebaseStorageBucket =
      'bhojanos-prod.firebasestorage.app';
  static const String functionsRegion = 'asia-south1';

  // Backend API Base URLs (Render Marketplace Production Backend by default;
  // override via --dart-define=API_BASE_URL=http://127.0.0.1:8080 for local E2E)
  static const String marketplaceBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://manaintibojanam-backend.onrender.com',
  );

  static String get apiBaseUrl => marketplaceBaseUrl;

  static const bool googleMapsFlutterEnabled = bool.fromEnvironment(
    'GOOGLE_MAPS_FLUTTER_ENABLED',
    defaultValue: false,
  );

  // Network Timeouts
  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 15);
}
