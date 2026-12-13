import 'package:flutter/material.dart';

const List<String> _bulan = [
  'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
  'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember',
];
const List<String> _hari = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];

/// 50000 -> "Rp 50.000"
String rupiah(int value) {
  final digits = value.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
    buffer.write(digits[i]);
  }
  return 'Rp ${value < 0 ? '-' : ''}$buffer';
}

String tanggalPanjang(DateTime d) => '${_hari[d.weekday - 1]}, ${d.day} ${_bulan[d.month - 1]} ${d.year}';

String tanggalSingkat(DateTime d) => '${d.day} ${_bulan[d.month - 1]} ${d.year}';

String jamMenit(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// Format yang diminta GraphQL untuk tipe Date: "2026-12-13"
String tanggalIso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

Color warnaStatus(String status) {
  switch (status) {
    case 'PAID':
      return Colors.green;
    case 'PENDING':
      return Colors.orange;
    case 'CANCELLED':
      return Colors.redAccent;
    default:
      return Colors.grey; // EXPIRED
  }
}
