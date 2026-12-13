import 'package:flutter/material.dart';

import '../models/booking.dart';

/// Satu baris jadwal jam. AVAILABLE bisa dipilih, BOOKED (merah) dan PAST (abu-abu) tidak.
class SlotTile extends StatelessWidget {
  final Slot slot;
  final bool dipilih;
  final VoidCallback? onTap;

  const SlotTile({super.key, required this.slot, this.dipilih = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    final booked = slot.status == 'BOOKED';
    final lewat = slot.status == 'PAST';
    final tidakBisa = booked || lewat;

    final Color warnaKartu = booked
        ? Colors.red.withOpacity(0.2)
        : lewat
            ? Colors.grey.withOpacity(0.15)
            : (dipilih ? Colors.green.withOpacity(0.4) : const Color(0xFF1E293B));
    final Color warnaChip = booked ? Colors.red : (lewat ? Colors.grey : Colors.green);

    return Card(
      color: warnaKartu,
      child: ListTile(
        title: Text(
          '${slot.startTime} - ${slot.endTime}',
          style: TextStyle(decoration: tidakBisa ? TextDecoration.lineThrough : null),
        ),
        trailing: Chip(
          label: Text(lewat ? 'LEWAT' : slot.status, style: const TextStyle(fontSize: 10, color: Colors.white)),
          backgroundColor: warnaChip,
        ),
        onTap: tidakBisa ? null : onTap,
      ),
    );
  }
}
