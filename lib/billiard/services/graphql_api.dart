import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';

/// Error yang pesannya aman ditampilkan langsung ke pengguna.
class ApiException implements Exception {
  final String message;
  ApiException(this.message);

  bool get perluLogin => message.toLowerCase().contains('login');

  @override
  String toString() => message;
}

/// Klien GraphQL sederhana: GraphQL pada dasarnya adalah HTTP POST berisi
/// {"query": ..., "variables": ...}. Token JWT dari backend dikirim lewat header Authorization.
class GraphQLApi {
  GraphQLApi._();
  static final GraphQLApi instance = GraphQLApi._();

  /// JWT dari backend (diisi setelah login Google berhasil).
  String? token;

  Future<Map<String, dynamic>> request(
    String query, {
    Map<String, dynamic>? variables,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };

    http.Response response;
    try {
      response = await http
          .post(
            Uri.parse(ApiConfig.graphqlUrl),
            headers: headers,
            body: jsonEncode({'query': query, 'variables': variables ?? <String, dynamic>{}}),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw ApiException('Server tidak merespons. Periksa koneksi lalu coba lagi.');
    } catch (_) {
      throw ApiException('Tidak dapat terhubung ke server (${ApiConfig.baseUrl}). '
          'Pastikan backend berjalan dan alamat API benar.');
    }

    Map<String, dynamic> body;
    try {
      body = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      throw ApiException('Respons server tidak valid (kode ${response.statusCode}).');
    }

    final errors = body['errors'];
    if (errors is List && errors.isNotEmpty) {
      final first = errors.first;
      final message = first is Map ? first['message']?.toString() : null;
      throw ApiException(message ?? 'Terjadi kesalahan pada server.');
    }
    final data = body['data'];
    if (data is! Map<String, dynamic>) {
      throw ApiException('Respons server kosong.');
    }
    return data;
  }
}
