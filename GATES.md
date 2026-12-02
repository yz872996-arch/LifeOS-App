# Gates: LifeOS known-issue repair

OWNS: lib/**, test/**, tool/**, pubspec.yaml, GATES.md

Scope: Repair the audited client defects without changing the visual design or production services, and verify the result across analysis, tests, Windows, and Android.

- [x] G0: the acceptance ledger is structurally valid
  CHECK: node C:/Users/ZYZ/.agents/skills/unlazy/scripts/gate-lint.mjs GATES.md
  EXPECT: LINT OK
  EVIDENCE: automatic-evidence=v1; definition-sha256=ade9d12fffc9829665f088b306067916b5c5b38cbb1fe9ece11dca7bbd5ba737; exit=0; EXPECT=matched; output-sha256=48630b7361dd44ee870917b12c3d19b9d7bdea738aaca16bb04d4cab83b772d2; output-bytes=8; shell=C:\Windows\system32\cmd.exe; cwd=C:\Users\ZYZ\Documents\Codex\2026-11-29\w\work\lifeos\app; path=94f9b8ba3b63/31 entries

- [x] G1: Dart static analysis reports no issues
  CHECK: flutter analyze
  EXPECT: No issues found!
  EVIDENCE: automatic-evidence=v1; definition-sha256=def4733d44e1b7c2406874433590e3d5501747f52462a5c0701134d34ced6732; exit=0; EXPECT=matched; output-sha256=2612ea1a873a23bbd9b60b72ac56c4e8f57a10c0a000a31adc0fe8a6bc84b2ce; output-bytes=200; shell=C:\Windows\system32\cmd.exe; cwd=C:\Users\ZYZ\Documents\Codex\2026-11-29\w\work\lifeos\app; path=94f9b8ba3b63/31 entries

- [x] G2: the complete Flutter test suite passes
  CHECK: flutter test
  EXPECT: All tests passed!
  EVIDENCE: automatic-evidence=v1; definition-sha256=b0c5c7eac1cebd97a444c8321c184da087193670732e19682190d1f059dae84e; exit=0; EXPECT=matched; output-sha256=405d3d5defdf7fe87dcd83e26bad36094576a50e17ba37d1e1cbaf44195949f6; output-bytes=10771; shell=C:\Windows\system32\cmd.exe; cwd=C:\Users\ZYZ\Documents\Codex\2026-11-29\w\work\lifeos\app; path=94f9b8ba3b63/31 entries

- [x] G3: the known-issue regression suite covers the audited failure modes
  CHECK: flutter test test/known_issues_test.dart
  EXPECT: All tests passed!
  EVIDENCE: automatic-evidence=v1; definition-sha256=99458059fdb4b93a4c265bf37ec8f62a88dfddc34439811832e482439504adf1; exit=0; EXPECT=matched; output-sha256=8657a6ecc8ccfc307852ac927d16145e462fdd231085a36e0ce4625565e8995b; output-bytes=1254; shell=C:\Windows\system32\cmd.exe; cwd=C:\Users\ZYZ\Documents\Codex\2026-11-29\w\work\lifeos\app; path=94f9b8ba3b63/31 entries

- [x] G4: the Windows desktop target still builds
  CHECK: flutter build windows --debug
  EXPECT: Built build\windows\x64\runner\Debug\LifeOS.exe
  EVIDENCE: automatic-evidence=v1; definition-sha256=c2ac7a277cbe9b6e45241de685a957cf416c593fd5c06ec48e07fc6b1de2aac4; exit=0; EXPECT=matched; output-sha256=1b1c3a4ccb9300ddb938d07ae8b5bc95edab087f6575e287cbfc8f0b38ee8ad2; output-bytes=229; shell=C:\Windows\system32\cmd.exe; cwd=C:\Users\ZYZ\Documents\Codex\2026-11-29\w\work\lifeos\app; path=94f9b8ba3b63/31 entries

- [x] G5: the Android target still builds
  CHECK: flutter build apk --debug
  EXPECT: Built build\app\outputs\flutter-apk\app-debug.apk
  EVIDENCE: automatic-evidence=v1; definition-sha256=b29bd79b84c14f1af84e58c2a93cfaf4ed5e8728d71cd6b27090b0f9da52370b; exit=0; EXPECT=matched; output-sha256=67b2d0f816cc654e33fc5433f8eacc818e419dd2ba88141b92f7b191e1425cfb; output-bytes=231; shell=C:\Windows\system32\cmd.exe; cwd=C:\Users\ZYZ\Documents\Codex\2026-11-29\w\work\lifeos\app; path=94f9b8ba3b63/31 entries
