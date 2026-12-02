class UserProfile {
  const UserProfile({
    required this.id,
    required this.username,
    required this.displayName,
    required this.avatar,
    required this.role,
    required this.familyId,
    required this.familyName,
  });

  final String id;
  final String username;
  final String displayName;
  final String avatar;
  final String role;
  final String familyId;
  final String familyName;

  bool get isOwner => role == 'owner';

  String get roleLabel => isOwner ? '家庭管理员' : '家庭成员';

  String get initial {
    final trimmed = avatar.trim();
    final isImage = trimmed.toLowerCase().startsWith('data:image/');
    final chosen = trimmed.isNotEmpty && !isImage
        ? avatar.trim()
        : displayName.trim();
    if (chosen.isEmpty) return 'L';
    return String.fromCharCode(chosen.runes.first);
  }

  UserProfile copyWith({String? displayName, String? avatar}) {
    return UserProfile(
      id: id,
      username: username,
      displayName: displayName ?? this.displayName,
      avatar: avatar ?? this.avatar,
      role: role,
      familyId: familyId,
      familyName: familyName,
    );
  }

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: (json['id'] ?? '').toString(),
      username: (json['username'] ?? '').toString(),
      displayName: (json['display_name'] ?? json['label'] ?? '家庭成员').toString(),
      avatar: (json['avatar'] ?? '').toString(),
      role: (json['role'] ?? 'member').toString(),
      familyId: (json['family_id'] ?? '').toString(),
      familyName: (json['family_name'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'username': username,
    'display_name': displayName,
    'avatar': avatar,
    'role': role,
    'family_id': familyId,
    'family_name': familyName,
  };
}

class FamilyInfo {
  const FamilyInfo({
    required this.id,
    required this.name,
    required this.ownerUserId,
  });

  final String id;
  final String name;
  final String ownerUserId;

  factory FamilyInfo.fromJson(Map<String, dynamic> json) {
    return FamilyInfo(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '我的家庭').toString(),
      ownerUserId: (json['owner_user_id'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'owner_user_id': ownerUserId,
  };
}

class FamilyMember {
  const FamilyMember({
    required this.id,
    required this.username,
    required this.displayName,
    required this.avatar,
    required this.role,
    required this.status,
  });

  final String id;
  final String username;
  final String displayName;
  final String avatar;
  final String role;
  final String status;

  bool get isOwner => role == 'owner';

  factory FamilyMember.fromJson(Map<String, dynamic> json) {
    return FamilyMember(
      id: (json['id'] ?? '').toString(),
      username: (json['username'] ?? '').toString(),
      displayName: (json['display_name'] ?? '').toString(),
      avatar: (json['avatar'] ?? '').toString(),
      role: (json['role'] ?? 'member').toString(),
      status: (json['status'] ?? 'active').toString(),
    );
  }
}
