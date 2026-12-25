import 'package:flutter/foundation.dart';

import '../models/booking.dart';
import '../utils/format.dart';
import 'graphql_api.dart';

/// Pemberitahuan bahwa data reservasi berubah (dibuat, dibatalkan, status pembayaran berubah).
/// Tab Riwayat mendengarkan ini dan langsung memuat ulang daftar, tanpa perlu ditarik manual.
class BookingEvents {
  static final ValueNotifier<int> changed = ValueNotifier<int>(0);
  static void notifyChanged() => changed.value++;
}

/// Operasi yang butuh login: buat/lihat/batalkan reservasi dan sinkronisasi status pembayaran.
class BookingService {
  // Daftar field yang diminta untuk setiap Booking
  static const String _fields = '''
    id code floorName startAt endAt durationHours totalAmount customerName customerPhone
    status statusLabel createdAt expiresAt canCancel
    table { id floorId name description specification stickSpecification pricePerHour isActive }
    payment { id method amount status statusLabel orderId snapToken paymentType paidAt }
  ''';

  static Future<Booking> createBooking({
    required int mejaId,
    required DateTime tanggal,
    required int jamMulai,
    required int durasiJam,
    required String metode, // 'CASH' | 'MIDTRANS'
    required String noWa,
  }) async {
    final data = await GraphQLApi.instance.request(
      r'mutation($input: CreateBookingInput!) { createBooking(input: $input) { ' + _fields + ' } }',
      variables: {
        'input': {
          'tableId': mejaId,
          'date': tanggalIso(tanggal),
          'startHour': jamMulai,
          'durationHours': durasiJam,
          'method': metode,
          'phone': noWa,
        },
      },
      timeout: const Duration(seconds: 40), // membuat token Midtrans bisa lebih lama
    );
    BookingEvents.notifyChanged();
    return Booking.fromJson(data['createBooking'] as Map<String, dynamic>);
  }

  static Future<List<Booking>> myBookings() async {
    final data = await GraphQLApi.instance.request('query { myBookings { $_fields } }');
    return (data['myBookings'] as List).map((e) => Booking.fromJson(e as Map<String, dynamic>)).toList();
  }

  static Future<Booking> getBooking(int id) async {
    final data = await GraphQLApi.instance.request(
      r'query($id: Int!) { booking(id: $id) { ' + _fields + ' } }',
      variables: {'id': id},
    );
    return Booking.fromJson(data['booking'] as Map<String, dynamic>);
  }

  static Future<Booking> cancelBooking(int id) async {
    final data = await GraphQLApi.instance.request(
      r'mutation($id: Int!) { cancelBooking(id: $id) { ' + _fields + ' } }',
      variables: {'id': id},
      timeout: const Duration(seconds: 40),
    );
    BookingEvents.notifyChanged();
    return Booking.fromJson(data['cancelBooking'] as Map<String, dynamic>);
  }

  /// Meminta BACKEND menanyakan status resmi ke Midtrans. Status tidak pernah dikirim dari aplikasi.
  static Future<Booking> syncPayment(int bookingId) async {
    final data = await GraphQLApi.instance.request(
      r'mutation($id: Int!) { syncPayment(bookingId: $id) { ' + _fields + ' } }',
      variables: {'id': bookingId},
      timeout: const Duration(seconds: 40),
    );
    BookingEvents.notifyChanged();
    return Booking.fromJson(data['syncPayment'] as Map<String, dynamic>);
  }
}
