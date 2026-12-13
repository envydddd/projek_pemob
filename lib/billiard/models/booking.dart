import 'meja.dart';

class Slot {
  final int hour;
  final String startTime;
  final String endTime;
  final String status; // AVAILABLE | BOOKED | PAST

  const Slot({required this.hour, required this.startTime, required this.endTime, required this.status});

  bool get tersedia => status == 'AVAILABLE';

  factory Slot.fromJson(Map<String, dynamic> j) => Slot(
        hour: j['hour'] as int,
        startTime: j['startTime'] as String,
        endTime: j['endTime'] as String,
        status: j['status'] as String,
      );
}

class BookingRules {
  final int openHour;
  final int closeHour;
  final int maxDurationHours;
  final int holdMinutes;
  final int maxDaysAhead;

  const BookingRules({
    required this.openHour,
    required this.closeHour,
    required this.maxDurationHours,
    required this.holdMinutes,
    required this.maxDaysAhead,
  });

  factory BookingRules.fromJson(Map<String, dynamic> j) => BookingRules(
        openHour: j['openHour'] as int,
        closeHour: j['closeHour'] as int,
        maxDurationHours: j['maxDurationHours'] as int,
        holdMinutes: j['holdMinutes'] as int,
        maxDaysAhead: j['maxDaysAhead'] as int,
      );
}

class PaymentConfig {
  final String clientKey;
  final bool isProduction;

  const PaymentConfig({required this.clientKey, required this.isProduction});

  factory PaymentConfig.fromJson(Map<String, dynamic> j) => PaymentConfig(
        clientKey: j['clientKey'] as String,
        isProduction: j['isProduction'] as bool,
      );
}

class PaymentInfo {
  final int id;
  final String method; // CASH | MIDTRANS
  final int amount;
  final String status; // PENDING | PAID | FAILED | EXPIRED | CANCELLED
  final String statusLabel;
  final String orderId;
  final String? snapToken;
  final String? paymentType;
  final DateTime? paidAt;

  const PaymentInfo({
    required this.id,
    required this.method,
    required this.amount,
    required this.status,
    required this.statusLabel,
    required this.orderId,
    this.snapToken,
    this.paymentType,
    this.paidAt,
  });

  bool get isMidtrans => method == 'MIDTRANS';

  factory PaymentInfo.fromJson(Map<String, dynamic> j) => PaymentInfo(
        id: j['id'] as int,
        method: j['method'] as String,
        amount: j['amount'] as int,
        status: j['status'] as String,
        statusLabel: j['statusLabel'] as String,
        orderId: j['orderId'] as String,
        snapToken: j['snapToken'] as String?,
        paymentType: j['paymentType'] as String?,
        paidAt: j['paidAt'] == null ? null : DateTime.parse(j['paidAt'] as String),
      );
}

class Booking {
  final int id;
  final String code;
  final Meja meja;
  final String floorName;
  final DateTime startAt;
  final DateTime endAt;
  final int durationHours;
  final int totalAmount;
  final String customerName;
  final String customerPhone;
  final String status; // PENDING | PAID | CANCELLED | EXPIRED
  final String statusLabel;
  final DateTime createdAt;
  final DateTime? expiresAt;
  final bool canCancel;
  final PaymentInfo? payment;

  const Booking({
    required this.id,
    required this.code,
    required this.meja,
    required this.floorName,
    required this.startAt,
    required this.endAt,
    required this.durationHours,
    required this.totalAmount,
    required this.customerName,
    required this.customerPhone,
    required this.status,
    required this.statusLabel,
    required this.createdAt,
    required this.expiresAt,
    required this.canCancel,
    required this.payment,
  });

  bool get lunas => status == 'PAID';
  bool get menunggu => status == 'PENDING';
  bool get perluBayarOnline => menunggu && (payment?.isMidtrans ?? false);

  factory Booking.fromJson(Map<String, dynamic> j) => Booking(
        id: j['id'] as int,
        code: j['code'] as String,
        meja: Meja.fromJson(j['table'] as Map<String, dynamic>),
        floorName: j['floorName'] as String,
        startAt: DateTime.parse(j['startAt'] as String),
        endAt: DateTime.parse(j['endAt'] as String),
        durationHours: j['durationHours'] as int,
        totalAmount: j['totalAmount'] as int,
        customerName: j['customerName'] as String,
        customerPhone: j['customerPhone'] as String,
        status: j['status'] as String,
        statusLabel: j['statusLabel'] as String,
        createdAt: DateTime.parse(j['createdAt'] as String),
        expiresAt: j['expiresAt'] == null ? null : DateTime.parse(j['expiresAt'] as String),
        canCancel: j['canCancel'] as bool,
        payment: j['payment'] == null ? null : PaymentInfo.fromJson(j['payment'] as Map<String, dynamic>),
      );
}
