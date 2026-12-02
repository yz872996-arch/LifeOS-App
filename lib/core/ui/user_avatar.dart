import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// 「自定义头像」以 data URI 的形式存在用户的 avatar 字段里。
bool isImageAvatar(String value) =>
    value.trim().toLowerCase().startsWith('data:image/');

final LinkedHashMap<String, Uint8List?> _avatarCache =
    LinkedHashMap<String, Uint8List?>();

Uint8List? decodeAvatarBytes(String value) {
  if (_avatarCache.containsKey(value)) {
    final cached = _avatarCache.remove(value);
    _avatarCache[value] = cached;
    return cached;
  }
  Uint8List? decode() {
    if (!isImageAvatar(value)) return null;
    final comma = value.indexOf(',');
    if (comma <= 0) return null;
    try {
      return base64Decode(value.substring(comma + 1).trim());
    } catch (_) {
      return null;
    }
  }

  final bytes = decode();
  _avatarCache[value] = bytes;
  while (_avatarCache.length > 8) {
    _avatarCache.remove(_avatarCache.keys.first);
  }
  return bytes;
}

class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.name,
    this.avatar = '',
    this.size = 40,
    this.showStatus = false,
  });

  final String name;
  final String avatar;
  final double size;
  final bool showStatus;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final imageBytes = decodeAvatarBytes(avatar);
    final chosen = avatar.trim().isNotEmpty && imageBytes == null
        ? avatar.trim()
        : name.trim();
    final initial = chosen.isEmpty
        ? 'L'
        : String.fromCharCode(chosen.runes.first);
    final seed = name.runes.fold<int>(0, (sum, value) => sum + value);
    final palettes = <List<Color>>[
      [t.accent, t.info],
      [t.info, t.accent],
      [t.amber, t.accent],
      [t.danger, t.amber],
    ];
    final colors = palettes[seed % palettes.length];

    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: colors,
              ),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white.withValues(alpha: 0.32)),
              boxShadow: [
                BoxShadow(
                  color: colors.first.withValues(alpha: 0.24),
                  blurRadius: size * 0.42,
                  offset: Offset(0, size * 0.12),
                ),
              ],
            ),
            child: imageBytes == null
                ? Text(
                    initial,
                    style: TextStyle(
                      fontSize: avatar.trim().isEmpty
                          ? size * 0.4
                          : size * 0.46,
                      height: 1,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  )
                : ClipOval(
                    child: Image.memory(
                      imageBytes,
                      width: size,
                      height: size,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) => Text(
                        initial,
                        style: TextStyle(
                          fontSize: size * 0.4,
                          height: 1,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
          ),
          if (showStatus)
            Positioned(
              right: 0,
              bottom: 1,
              child: Container(
                width: size * 0.25,
                height: size * 0.25,
                decoration: BoxDecoration(
                  color: t.accent,
                  shape: BoxShape.circle,
                  border: Border.all(color: t.surface, width: 2),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
