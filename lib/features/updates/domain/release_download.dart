String resolveReleaseDownloadUrl(String baseUrl, String downloadUrl) {
  final download = Uri.tryParse(downloadUrl.trim());
  final base = Uri.tryParse(baseUrl.trim());
  final resolved = download?.hasScheme == true
      ? download
      : base?.resolveUri(download ?? Uri());
  if (resolved == null ||
      !resolved.hasScheme ||
      resolved.host.isEmpty ||
      (resolved.scheme != 'http' && resolved.scheme != 'https')) {
    throw const FormatException('更新包下载地址无效');
  }
  return resolved.toString();
}

/// Only send the device credential back to the configured LifeOS server.
bool shouldAuthenticateReleaseDownload(String baseUrl, String downloadUrl) {
  final base = Uri.tryParse(baseUrl.trim());
  final download = Uri.tryParse(downloadUrl.trim());
  if (base == null ||
      download == null ||
      base.host.isEmpty ||
      download.host.isEmpty) {
    return false;
  }
  return base.scheme == download.scheme &&
      base.host.toLowerCase() == download.host.toLowerCase() &&
      base.port == download.port;
}
