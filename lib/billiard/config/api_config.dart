/// Alamat backend FastAPI.
///
/// Nilai bawaan `http://localhost:8000` dipakai untuk HP ASLI lewat kabel USB
/// (jalankan sekali:  adb reverse tcp:8000 tcp:8000).
///
/// Untuk ANDROID EMULATOR, jalankan dengan:
///   flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
/// Untuk HP asli lewat Wi-Fi (satu jaringan dengan komputer):
///   flutter run --dart-define=API_BASE_URL=http://192.168.x.x:8000
class ApiConfig {
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:8000',
  );

  static String get graphqlUrl => '$baseUrl/graphql';
}
