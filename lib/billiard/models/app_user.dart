class AppUser {
  final int id;
  final String name;
  final String email;
  final String? phone;
  final String role;
  final String? photoUrl; // foto profil dari akun Google (hanya ada di HP)

  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.role,
    this.photoUrl,
  });

  factory AppUser.fromJson(Map<String, dynamic> j, {String? photoUrl}) => AppUser(
        id: j['id'] as int,
        name: j['name'] as String,
        email: j['email'] as String,
        phone: j['phone'] as String?,
        role: j['role'] as String,
        photoUrl: photoUrl,
      );
}
