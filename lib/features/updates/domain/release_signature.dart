import 'dart:convert';

import 'package:cryptography/cryptography.dart';

import 'client_release.dart';

/// The security-relevant manifest fields covered by the Ed25519 signature.
///
/// Keep this payload shape in sync with tools/update_manifest_signing.py on the
/// server; both sides hash the canonical JSON, not the key order here.
String canonicalReleasePayload(ClientRelease release) {
  return jsonEncode({
    'build': release.build,
    'download_url': release.downloadUrl,
    'file': release.file,
    'mandatory': release.mandatory,
    'platform': release.platform,
    'sha256': release.sha256,
    'size': release.size,
    'version': release.version,
  });
}

Future<bool> verifyReleaseSignature(
  ClientRelease release, {
  required String publicKeyBase64,
}) async {
  final keyText = publicKeyBase64.trim();
  if (keyText.isEmpty) return false;
  try {
    final keyBytes = base64.decode(keyText);
    final signatureBytes = base64.decode(release.signature);
    if (keyBytes.length != 32 || signatureBytes.length != 64) return false;
    return await Ed25519().verify(
      utf8.encode(canonicalReleasePayload(release)),
      signature: Signature(
        signatureBytes,
        publicKey: SimplePublicKey(keyBytes, type: KeyPairType.ed25519),
      ),
    );
  } on FormatException {
    return false;
  }
}
