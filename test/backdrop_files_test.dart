import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/features/appearance/data/backdrop_files.dart';
import 'package:path/path.dart' as p;

void main() {
  test('只接受本功能生成的背景文件名', () {
    expect(isBackdropFileName('backdrop_123.jpg'), isTrue);
    expect(isBackdropFileName('backdrop_video_123.mp4'), isTrue);
    expect(isBackdropFileName('notes.txt'), isFalse);
    expect(isBackdropFileName('backdrop_'), isFalse);
  });

  test('拒绝支持目录之外的路径和目录穿越', () {
    final root = p.join(p.separator, 'app', 'support');
    expect(
      isSafeBackdropPath(root: root, path: p.join(root, 'backdrop_1.jpg')),
      isTrue,
    );
    expect(
      isSafeBackdropPath(
        root: root,
        path: p.join(root, '..', 'backdrop_1.jpg'),
      ),
      isFalse,
    );
    expect(
      isSafeBackdropPath(
        root: root,
        path: p.join(p.separator, 'Windows', 'System32', 'backdrop_1.jpg'),
      ),
      isFalse,
    );
    expect(
      isSafeBackdropPath(root: root, path: p.join(root, 'passwords.txt')),
      isFalse,
    );
  });
}
