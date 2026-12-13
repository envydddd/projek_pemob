/// Satu meja billiard. Data berasal dari database (MariaDB) lewat GraphQL.
class Meja {
  final int id;
  final int floorId;
  final String nama;
  final String deskripsi;
  final String spesifikasiMeja;
  final String spesifikasiStik;
  final int hargaPerJam;
  final bool aktif;

  const Meja({
    required this.id,
    required this.floorId,
    required this.nama,
    required this.deskripsi,
    required this.spesifikasiMeja,
    required this.spesifikasiStik,
    required this.hargaPerJam,
    required this.aktif,
  });

  factory Meja.fromJson(Map<String, dynamic> j) => Meja(
        id: j['id'] as int,
        floorId: j['floorId'] as int,
        nama: j['name'] as String,
        deskripsi: (j['description'] as String?) ?? '',
        spesifikasiMeja: (j['specification'] as String?) ?? '',
        spesifikasiStik: (j['stickSpecification'] as String?) ?? '',
        hargaPerJam: j['pricePerHour'] as int,
        aktif: j['isActive'] as bool,
      );
}
