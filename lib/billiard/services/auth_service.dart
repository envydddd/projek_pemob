import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_user.dart';
import 'graphql_api.dart';

/// Mengelola login dan SESI pengguna.
///
/// Dua cara masuk: (1) Google, (2) email + password. Keduanya menghasilkan JWT dari backend.
/// JWT dan data pengguna disimpan di HP, jadi pengguna TIDAK logout otomatis saat aplikasi
/// ditutup. Setiap aplikasi dibuka, token diperpanjang (refreshSession). Logout hanya terjadi
/// jika pengguna menekan Keluar, atau token benar-benar kedaluwarsa/ditolak server.
class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();

  // Web Client ID (tipe "Web application"). HARUS sama dengan GOOGLE_WEB_CLIENT_ID di file .env backend.
  static const String _serverClientId =
      '793836637604-frkjcame8pm94mit6ag3dfopt9ir8bk8.apps.googleusercontent.com';

  static const String _kToken = 'auth_token';
  static const String _kUser = 'auth_user';

  static const String _googleMutation = r'''
    mutation($idToken: String!) {
      loginWithGoogle(idToken: $idToken) { token user { id name email phone role } }
    }
  ''';
  static const String _loginMutation = r'''
    mutation($email: String!, $password: String!) {
      loginWithPassword(email: $email, password: $password) { token user { id name email phone role } }
    }
  ''';
  static const String _registerMutation = r'''
    mutation($name: String!, $email: String!, $password: String!) {
      registerWithPassword(name: $name, email: $email, password: $password) {
        token user { id name email phone role }
      }
    }
  ''';
  static const String _refreshMutation = '''
    mutation { refreshSession { token user { id name email phone role } } }
  ''';

  bool _initialized = false;
  AppUser? user;

  bool get isLoggedIn => user != null && GraphQLApi.instance.token != null;

  /// Dipanggil sekali di main(): menyiapkan Google lalu memulihkan sesi yang tersimpan.
  Future<void> init() async {
    if (_initialized) return;
    await GoogleSignIn.instance.initialize(serverClientId: _serverClientId);
    _initialized = true;

    await _pulihkanSesi();
    if (isLoggedIn) return;

    // Belum ada sesi tersimpan: coba auto-login Google (dilewati bila backend belum terjangkau)
    try {
      final attempt = GoogleSignIn.instance.attemptLightweightAuthentication();
      if (attempt != null) {
        final account = await attempt;
        if (account != null) {
          await _loginGoogleKeBackend(account, timeout: const Duration(seconds: 8));
        }
      }
    } catch (e) {
      debugPrint('Auto-login Google dilewati: $e');
    }
  }

  // ------------------------------------------------------------------ sesi tersimpan
  Future<void> _pulihkanSesi() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_kToken);
    if (token == null) return;

    GraphQLApi.instance.token = token;
    final cached = prefs.getString(_kUser);
    if (cached != null) {
      try {
        user = AppUser.fromJson(jsonDecode(cached) as Map<String, dynamic>);
      } catch (_) {
        user = null;
      }
    }

    try {
      // Memvalidasi token sekaligus memperpanjang masa berlakunya
      final data = await GraphQLApi.instance.request(
        _refreshMutation,
        timeout: const Duration(seconds: 8),
        notifyUnauthorized: false,
      );
      await _simpanSesi(data['refreshSession'] as Map<String, dynamic>, photoUrl: user?.photoUrl);
    } on ApiException catch (e) {
      if (e.unauthorized) {
        await _hapusSesi(); // token kedaluwarsa/ditolak server: harus login ulang
      } else if (user == null) {
        GraphQLApi.instance.token = null; // backend tak terjangkau dan tak ada data tersimpan
      }
      // selain itu: backend sedang tak terjangkau tetapi data tersimpan ada -> tetap dianggap login
    }
  }

  Future<void> _simpanSesi(Map<String, dynamic> payload, {String? photoUrl}) async {
    final token = payload['token'] as String;
    GraphQLApi.instance.token = token;
    user = AppUser.fromJson(payload['user'] as Map<String, dynamic>, photoUrl: photoUrl);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kToken, token);
    await prefs.setString(_kUser, jsonEncode(user!.toJson()));
  }

  Future<void> _hapusSesi() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kToken);
    await prefs.remove(_kUser);
    GraphQLApi.instance.token = null;
    user = null;
  }

  // ------------------------------------------------------------------ email + password
  /// Melempar [ApiException] (pesan siap tampil) jika email/password salah.
  Future<AppUser?> signInWithPassword(String email, String password) async {
    final data = await GraphQLApi.instance.request(
      _loginMutation,
      variables: {'email': email.trim(), 'password': password},
    );
    await _simpanSesi(data['loginWithPassword'] as Map<String, dynamic>);
    return user;
  }

  /// Mendaftar akun baru lalu langsung masuk.
  Future<AppUser?> registerWithPassword(String name, String email, String password) async {
    final data = await GraphQLApi.instance.request(
      _registerMutation,
      variables: {'name': name.trim(), 'email': email.trim(), 'password': password},
    );
    await _simpanSesi(data['registerWithPassword'] as Map<String, dynamic>);
    return user;
  }

  // ------------------------------------------------------------------ Google
  /// Mengembalikan null jika dibatalkan; melempar [ApiException] jika backend menolak.
  /// Akun baru dibuat otomatis di backend (dan langsung tampil di Admin Panel).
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
      await _loginGoogleKeBackend(account);
    } catch (_) {
      await GoogleSignIn.instance.signOut();
      rethrow;
    }
    return user;
  }

  Future<void> _loginGoogleKeBackend(
    GoogleSignInAccount account, {
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final auth = await account.authentication; // aman untuk versi sinkron maupun async
    final idToken = auth.idToken;
    if (idToken == null) {
      throw ApiException('Google tidak mengembalikan ID token. Periksa serverClientId.');
    }
    final data = await GraphQLApi.instance.request(
      _googleMutation,
      variables: {'idToken': idToken},
      timeout: timeout,
    );
    await _simpanSesi(data['loginWithGoogle'] as Map<String, dynamic>, photoUrl: account.photoUrl);
  }

  // ------------------------------------------------------------------ profil & logout
  Future<void> updatePhone(String phone) async {
    final data = await GraphQLApi.instance.request(
      r'mutation($phone: String) { updateProfile(phone: $phone) { id name email phone role } }',
      variables: {'phone': phone},
    );
    user = AppUser.fromJson(data['updateProfile'] as Map<String, dynamic>, photoUrl: user?.photoUrl);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kUser, jsonEncode(user!.toJson()));
  }

  Future<void> signOut() async {
    try {
      await GoogleSignIn.instance.signOut();
    } catch (e) {
      debugPrint('Google signOut: $e');
    }
    await _hapusSesi();
  }
}
