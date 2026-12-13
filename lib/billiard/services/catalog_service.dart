import '../models/booking.dart';
import '../models/lantai.dart';
import '../utils/format.dart';
import 'graphql_api.dart';

/// Data publik (boleh diakses tamu): lantai, meja, jadwal, aturan booking.
class CatalogService {
  static const String _floorsQuery = '''
    query Floors {
      floors {
        id name description isActive
        tables { id floorId name description specification stickSpecification pricePerHour isActive }
      }
    }
  ''';

  static const String _slotsQuery = r'''
    query Availability($tableId: Int!, $date: Date!) {
      availability(tableId: $tableId, date: $date) { hour startTime endTime status }
    }
  ''';

  static const String _rulesQuery = '''
    query Rules { bookingRules { openHour closeHour maxDurationHours holdMinutes maxDaysAhead } }
  ''';

  static Future<List<Lantai>> fetchLantai() async {
    final data = await GraphQLApi.instance.request(_floorsQuery);
    return (data['floors'] as List).map((e) => Lantai.fromJson(e as Map<String, dynamic>)).toList();
  }

  static Future<List<Slot>> fetchSlots(int mejaId, DateTime tanggal) async {
    final data = await GraphQLApi.instance.request(
      _slotsQuery,
      variables: {'tableId': mejaId, 'date': tanggalIso(tanggal)},
    );
    return (data['availability'] as List).map((e) => Slot.fromJson(e as Map<String, dynamic>)).toList();
  }

  static Future<BookingRules> fetchRules() async {
    final data = await GraphQLApi.instance.request(_rulesQuery);
    return BookingRules.fromJson(data['bookingRules'] as Map<String, dynamic>);
  }
}
