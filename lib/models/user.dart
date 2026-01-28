class User {
  final String id;
  final String name;
  final String username;
  final String email;
  final String role;
  final String? profileImage;
  final String? office;

  User({
    required this.id,
    required this.name,
    required this.username,
    required this.email,
    required this.role,
    this.profileImage,
    this.office,
  });

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: json['id'].toString(), 
      name: json['name'] ?? json['nama_lengkap'] ?? json['user_name'] ?? 'No Name',
      username: json['username'] ?? json['email'] ?? '-', // Fallback to email if username missing
      email: json['email'] ?? '',
      role: json['role'] ?? json['role_name'] ?? 'teknisi',
      profileImage: json['profile_image'] ?? json['foto'],
      office: json['kantor'] ?? json['nama_kantor'] ?? json['office_name'],
    );
  }
}
