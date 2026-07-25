class UserProfile {
  const UserProfile({
    required this.name,
    required this.email,
    required this.role,
    this.autoSync = true,
    this.simulateOffline = false,
  });

  final String name;
  final String email;
  final String role;
  final bool autoSync;
  final bool simulateOffline;

  UserProfile copyWith({
    String? name,
    String? email,
    String? role,
    bool? autoSync,
    bool? simulateOffline,
  }) {
    return UserProfile(
      name: name ?? this.name,
      email: email ?? this.email,
      role: role ?? this.role,
      autoSync: autoSync ?? this.autoSync,
      simulateOffline: simulateOffline ?? this.simulateOffline,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'email': email,
        'role': role,
        'autoSync': autoSync,
        'simulateOffline': simulateOffline,
      };

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
        name: json['name'] as String? ?? 'Alex Rivera',
        email: json['email'] as String? ?? 'alex@digitask.app',
        role: json['role'] as String? ?? 'Order Manager',
        autoSync: json['autoSync'] as bool? ?? true,
        simulateOffline: json['simulateOffline'] as bool? ?? false,
      );

  static const defaults = UserProfile(
    name: 'Alex Rivera',
    email: 'alex@digitask.app',
    role: 'Order Manager',
  );
}
