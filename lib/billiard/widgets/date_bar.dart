import 'package:flutter/material.dart';

import '../utils/format.dart';

/// Pemilih tanggal: tombol hari sebelumnya/berikutnya + ketuk teks untuk membuka kalender.
class DateBar extends StatelessWidget {
  final DateTime tanggal;
  final DateTime firstDate;
  final DateTime lastDate;
  final ValueChanged<DateTime> onChanged;

  const DateBar({
    super.key,
    required this.tanggal,
    required this.firstDate,
    required this.lastDate,
    required this.onChanged,
  });

  Future<void> _pilih(BuildContext context) async {
    final hasil = await showDatePicker(
      context: context,
      initialDate: tanggal,
      firstDate: firstDate,
      lastDate: lastDate,
    );
    if (hasil != null) onChanged(DateUtils.dateOnly(hasil));
  }

  @override
  Widget build(BuildContext context) {
    final sebelum = tanggal.subtract(const Duration(days: 1));
    final sesudah = tanggal.add(const Duration(days: 1));
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade800),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.chevron_left),
            onPressed: sebelum.isBefore(firstDate) ? null : () => onChanged(DateUtils.dateOnly(sebelum)),
          ),
          Expanded(
            child: InkWell(
              onTap: () => _pilih(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.calendar_month, size: 18, color: Colors.blueAccent),
                    const SizedBox(width: 8),
                    Text(tanggalPanjang(tanggal), style: const TextStyle(fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right),
            onPressed: sesudah.isAfter(lastDate) ? null : () => onChanged(DateUtils.dateOnly(sesudah)),
          ),
        ],
      ),
    );
  }
}
