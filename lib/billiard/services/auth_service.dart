import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../models/app_user.dart';
import 'graphql_api.dart';

/// Login Google di HP -> kirim ID token ke backend -> backend memverifikasi ke Google
/// lalu mengembalikan JWT milik aplikasi. JWT itulah yang dipakai untuk semua request GraphQL.
class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();

  // Web Client ID (tipe "Web application"). HARUS sama dengan GOOGLE_WEB_CLIENT_ID di file .env backend.
  // Jika file auth_service.dart lama Anda berisi ID yang berbeda, pakai ID dari file lama itu.
  static const String _serverClientId =
      '793836637604-frkjcame8pm94mit6ag3dfopt9ir8bk8.apps.googleusercontent.com';

  static const String _loginMutation = r'''
    mutation($idToken: String!) {
      loginWithGoogle(idToken: $idToken) { token user { id name email phone role } }
    }
  ''';

  bool _initialized = false;
  AppUser? user;

  bool get isLoggedIn => user != null && GraphQLApi.instance.token != null;

  Future<void> init() async {
    if (_initialized) return;
    await GoogleSignIn.instance.initialize(serverClientId: _serverClientId);
    _initialized = true;

    // Auto-login jika pengguna pernah login (dilewati bila backend belum bisa dijangkau)
    try {
      final attempt = GoogleSignIn.instance.attemptLightweightAuthentication();
      if (attempt != null) {
        final account = await attempt;
        if (account != null) {
          await _loginBackend(account, timeout: const Duration(seconds: 8));
        }
      }
    } catch (e) {
      debugPrint('Auto-login dilewati: $e');
    }
  }

  /// Mengembalikan null jika dibatalkan; melempar [ApiException] jika backend menolak.
  Future<AppUser?> signIn() async {
    await init();
    GoogleSignInAccount account;
    try {
      account = await GoogleSignIn.instance.authenticate();
    } catch (e) {
      debugPrint('Google sign in dibatalkan/gagal: $e');
      return null;
    }
    try {
      await _loginBackend(account);
    } catch (_) {
      await GoogleSignIn.instance.signOut();
      rethrow;
    }
    return user;
  }

  Future<void> _loginBackend(
    GoogleSignInAccount account, {
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final auth = await account.authentication; // aman untuk versi sinkron maupun async
    final idToken = auth.idToken;
    if (idToken == null) {
      throw ApiException('Google tidak mengembalikan ID token. Periksa serverClientId.');
    }
    final data = await GraphQLApi.instance.request(
      _loginMutation,
      variables: {'idToken': idToken},
      timeout: timeout,
    );
    final payload = data['loginWithGoogle'] as Map<String, dynamic>;
    GraphQLApi.instance.token = payload['token'] as String;
    user = AppUser.fromJson(payload['user'] as Map<String, dynamic>, photoUrl: account.photoUrl);
  }

  Future<void> updatePhone(String phone) async {
    final data = await GraphQLApi.instance.request(
      r'mutation($phone: String) { updateProfile(phone: $phone) { id name email phone role } }',
      variables: {'phone': phone},
    );
    user = AppUser.fromJson(
      data['updateProfile'] as Map<String, dynamic>,
      photoUrl: user?.photoUrl,
    );
  }

  Future<void> signOut() async {
    try {
      await GoogleSignIn.instance.signOut();
    } catch (e) {
      debugPrint('Google signOut: $e');
    }
    user = null;
    GraphQLApi.instance.token = null;
  }
}
