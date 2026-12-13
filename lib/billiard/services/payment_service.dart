import '../models/booking.dart';
import 'graphql_api.dart';

/// Konfigurasi pembayaran dari backend. Server Key TIDAK PERNAH ada di aplikasi;
/// Snap token dibuat oleh backend FastAPI saat reservasi dibuat.
class PaymentService {
  static Future<PaymentConfig> fetchConfig() async {
    final data = await GraphQLApi.instance.request('query { paymentConfig { clientKey isProduction } }');
    return PaymentConfig.fromJson(data['paymentConfig'] as Map<String, dynamic>);
  }
}
