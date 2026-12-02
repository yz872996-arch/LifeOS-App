class Device {
  const Device({
    required this.id,
    required this.label,
    required this.platform,
    required this.role,
  });

  final String id;
  final String label;
  final String platform;
  final String role;

  factory Device.fromJson(Map<String, dynamic> json) {
    return Device(
      id: (json['id'] ?? '').toString(),
      label: (json['label'] ?? '我的设备').toString(),
      platform: (json['platform'] ?? '').toString(),
      role: (json['role'] ?? 'owner').toString(),
    );
  }
}
