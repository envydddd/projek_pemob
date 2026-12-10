import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();

  // Ganti dengan Client ID bertipe "Web application" dari Google Cloud
  static const String _serverClientId =
      '793836637604-frkjcame8pm94mit6ag3dfopt9ir8bk8.apps.googleusercontent.com';

  bool _initialized = false;
  GoogleSignInAccount? currentUser;

  /// Wajib dipanggil (dan di-await) sebelum method GoogleSignIn lain.
  Future<void> init() async {
    if (_initialized) return;
    debugPrint('SERVER CLIENT ID DIPAKAI: $_serverClientId');
    await GoogleSignIn.instance.initialize(serverClientId: _serverClientId);
    _initialized = true;

    // Coba login otomatis kalau user pernah login sebelumnya
    try {
      final hasil = GoogleSignIn.instance.attemptLightweightAuthentication();
      if (hasil != null) currentUser = await hasil;
    } catch (e) {
      debugPrint('Lightweight auth gagal: $e');
    }
  }

  Future<GoogleSignInAccount?> signIn() async {
    await init();
    try {
      currentUser = await GoogleSignIn.instance.authenticate();
      return currentUser;
    } on GoogleSignInException catch (e) {
      debugPrint('GOOGLE SIGN IN ERROR -> code: ${e.code}, desc: ${e.description}');
      return null;
    } catch (e) {
      debugPrint('GOOGLE SIGN IN ERROR (lain) -> $e');
      return null;
    }
  }

  Future<void> signOut() async {
    await GoogleSignIn.instance.signOut();
    currentUser = null;
  }
}