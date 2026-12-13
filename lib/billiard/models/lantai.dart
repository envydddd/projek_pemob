import 'meja.dart';

class Lantai {
  final int id;
  final String nama;
  final String deskripsi;
  final List<Meja> meja;

  const Lantai({
    required this.id,
    required this.nama,
    required this.deskripsi,
    required this.meja,
  });

  factory Lantai.fromJson(Map<String, dynamic> j) => Lantai(
        id: j['id'] as int,
        nama: j['name'] as String,
        deskripsi: (j['description'] as String?) ?? '',
        meja: ((j['tables'] as List?) ?? [])
            .map((e) => Meja.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}
