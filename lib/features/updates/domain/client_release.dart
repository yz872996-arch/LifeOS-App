class ClientRelease {
  const ClientRelease({
    required this.platform,
    required this.version,
    required this.build,
    required this.notes,
    required this.file,
    required this.sha256,
    required this.size,
    required this.downloadUrl,
    required this.mandatory,
    required this.signature,
  });

  final String platform;
  final String version;
  final int? build;
  final String notes;
  final String file;
  final String sha256;
  final int size;
  final String downloadUrl;
  final bool mandatory;
  final String signature;

  factory ClientRelease.fromJson(Map<String, dynamic> json) {
    final version = (json['version'] ?? '').toString();
    final file = (json['file'] ?? '').toString();
    final sha = (json['sha256'] ?? '').toString().toLowerCase();
    final url = (json['download_url'] ?? '').toString();
    final signature = (json['signature'] ?? '').toString();
    if (version.isEmpty ||
        !_isPlainFileName(file) ||
        sha.length != 64 ||
        url.isEmpty ||
        signature.isEmpty) {
      throw const FormatException('更新清单不完整');
    }
    return ClientRelease(
      platform: (json['platform'] ?? '').toString(),
      version: version,
      build: int.tryParse('${json['build'] ?? ''}'),
      notes: (json['notes'] ?? '').toString(),
      file: file,
      sha256: sha,
      size: int.tryParse('${json['size'] ?? 0}') ?? 0,
      downloadUrl: url,
      mandatory: json['mandatory'] == true,
      signature: signature,
    );
  }
}

bool _isPlainFileName(String value) {
  return value.isNotEmpty &&
      value != '.' &&
      value != '..' &&
      !value.contains('/') &&
      !value.contains(r'\') &&
      !value.contains('\x00');
}

int compareClientVersions(
  String currentVersion,
  int currentBuild,
  ClientRelease release,
) {
  final current = _versionParts(currentVersion);
  final next = _versionParts(release.version);
  final length = current.length > next.length ? current.length : next.length;
  for (var i = 0; i < length; i++) {
    final left = i < current.length ? current[i] : 0;
    final right = i < next.length ? next[i] : 0;
    if (left != right) return right.compareTo(left);
  }
  return (release.build ?? 0).compareTo(currentBuild);
}

List<int> _versionParts(String value) {
  return value
      .split(RegExp(r'[.+-]'))
      .map((part) => int.tryParse(part) ?? 0)
      .toList(growable: false);
}
