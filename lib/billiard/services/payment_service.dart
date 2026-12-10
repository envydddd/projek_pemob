import 'dart:convert';
import 'package:http/http.dart' as http;

class PaymentService {
  // Emulator Android -> 10.0.2.2 (= localhost komputer).
  // HP asli -> ganti dengan IP LAN komputer, mis. 'http://192.168.1.10:3000'
  static const String baseUrl = 'http://localhost:3000';

  // Client Key sandbox (BUKAN server key)
  static const String clientKey = 'SB-Mid-client-nnbYeZX48vjIEeZ3';

  static Future<String> buatSnapToken({
    required String orderId,
    required int amount,
    required String nama,
    required String email,
    required String phone,
    required String namaMeja,
    required String jam,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/create-transaction'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'orderId': orderId,
        'amount': amount,
        'nama': nama,
        'email': email,
        'phone': phone,
        'namaMeja': namaMeja,
        'jam': jam,
      }),
    );

    if (res.statusCode != 200) {
      throw Exception('Gagal membuat transaksi: ${res.body}');
    }
    return jsonDecode(res.body)['token'] as String;
  }
}