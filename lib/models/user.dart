class User {
  final int id;
  final String name;
  final String email;
  final String? fcmToken;
  final String role;

  User({
    required this.id,
    required this.name,
    required this.email,
    this.fcmToken,
    required this.role,
  });

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: json['id'],
      name: json['name'],
      email: json['email'],
      fcmToken: json['fcm_token'],
      role: json['role'] ?? 'customer',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'email': email,
      'fcm_token': fcmToken,
      'role': role,
    };
  }
}