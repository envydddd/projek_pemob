
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config/api_config.dart';

class ApiException implements Exception {
  final String message;
  final bool unauthorized;

  ApiException(this.message, {this.unauthorized = false});

  bool get perluLogin => unauthorized;

  @override
  String toString() => message;
}

class GraphQLApi {
  GraphQLApi._();

  static final GraphQLApi instance = GraphQLApi._();

  String? token;
  Future<void> Function()? onUnauthorized;

  bool _menanganiSesiBerakhir = false;

  Future<Map<String, dynamic>> request(
      String query, {
        Map<String, dynamic>? variables,
        Duration timeout = const Duration(seconds: 20),
        bool notifyUnauthorized = true,
      }) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };

    http.Response response;

    try {
      response = await http
          .post(
        Uri.parse(ApiConfig.graphqlUrl),
        headers: headers,
        body: jsonEncode({
          'query': query,
          'variables': variables ?? <String, dynamic>{},
        }),
      )
          .timeout(timeout);
    } on TimeoutException {
      throw ApiException(
        'Server tidak merespons. Periksa koneksi lalu coba lagi.',
      );
    } catch (e) {
      debugPrint('GRAPHQL CONNECTION ERROR: $e');

      throw ApiException(
        'Tidak dapat terhubung ke server. Periksa koneksi dan alamat API.',
      );
    }

    debugPrint('GRAPHQL URL: ${ApiConfig.graphqlUrl}');
    debugPrint('GRAPHQL HTTP STATUS: ${response.statusCode}');
    debugPrint('GRAPHQL RESPONSE: ${response.body}');

    if (response.bodyBytes.isEmpty) {
      throw ApiException(
        'Server mengirim respons kosong (HTTP ${response.statusCode}).',
      );
    }

    dynamic decoded;

    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (e) {
      throw ApiException(
        'Respons server bukan JSON yang valid (HTTP ${response.statusCode}).',
      );
    }

    if (decoded is! Map) {
      throw ApiException(
        'Format respons server tidak sesuai (HTTP ${response.statusCode}).',
      );
    }

    final body = Map<String, dynamic>.from(decoded);

    // Periksa error GraphQL terlebih dahulu.
    final errors = body['errors'];

    if (errors is List && errors.isNotEmpty) {
      final first = errors.first;

      final message = first is Map
          ? first['message']?.toString() ??
          'Terjadi kesalahan pada server.'
          : 'Terjadi kesalahan pada server.';

      debugPrint('GRAPHQL ERROR: $errors');

      final belumLogin =
      message.toLowerCase().contains('login terlebih dahulu');

      if (belumLogin && token != null && notifyUnauthorized) {
        _tanganiSesiBerakhir();
      }

      throw ApiException(
        message,
        unauthorized: belumLogin,
      );
    }

    // Periksa status HTTP.
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        'Server mengalami kesalahan HTTP ${response.statusCode}.',
        unauthorized: response.statusCode == 401,
      );
    }

    // Periksa data GraphQL.
    final data = body['data'];

    if (data == null) {
      debugPrint('GRAPHQL DATA NULL. RESPONSE: $body');

      throw ApiException(
        'Server tidak mengembalikan data. Periksa log backend.',
      );
    }

    if (data is! Map) {
      debugPrint('GRAPHQL DATA FORMAT INVALID: $data');

      throw ApiException(
        'Format data dari server tidak sesuai.',
      );
    }

    return Map<String, dynamic>.from(data);
  }

  void _tanganiSesiBerakhir() {
    final handler = onUnauthorized;

    if (handler == null || _menanganiSesiBerakhir) return;

    _menanganiSesiBerakhir = true;

    handler().whenComplete(() {
      _menanganiSesiBerakhir = false;
    });
  }
}
