# Gates: instant overview startup

OWNS: lib/features/dashboard/**, lib/features/auth/application/session.dart, lib/app/**, lib/main.dart, lib/core/platform/app_startup_diagnostics.dart, test/startup_cache_test.dart, GATES-startup.md

Scope: Make cached overview data available on the first frame, remove the boot-route gate, validate the session in the background, and refresh after resume or a local day change without mixing accounts.

- [x] G0: the acceptance ledger is structurally valid
  CHECK: node C:/Users/ZYZ/.agents/skills/unlazy/scripts/gate-lint.mjs GATES-startup.md
  EXPECT: LINT OK
  EVIDENCE: automatic-evidence=v1; definition-sha256=d5d3e7eb05126816bf306c45187cf1eaa2eaf123d2b71d5d8794d1a9928374a9; exit=0; EXPECT=matched; output-sha256=48630b7361dd44ee870917b12c3d19b9d7bdea738aaca16bb04d4cab83b772d2; output-bytes=8; shell=C:\Windows\system32\cmd.exe; cwd=C:\Users\ZYZ\Documents\Codex\2026-11-29\w\work\lifeos\app; path=94f9b8ba3b63/31 entries

- [x] G1: Dart static analysis reports no issues
  CHECK: flutter analyze
  EXPECT: No issues found!
  EVIDENCE: automatic-evidence=v1; definition-sha256=def4733d44e1b7c2406874433590e3d5501747f52462a5c0701134d34ced6732; exit=0; EXPECT=matched; output-sha256=2612ea1a873a23bbd9b60b72ac56c4e8f57a10c0a000a31adc0fe8a6bc84b2ce; output-bytes=200; shell=C:\Windows\system32\cmd.exe; cwd=C:\Users\ZYZ\Documents\Codex\2026-11-29\w\work\lifeos\app; path=94f9b8ba3b63/31 entries

- [x] G2: the complete Flutter test suite passes
  CHECK: flutter test
  EXPECT: All tests passed!
  EVIDENCE: automatic-evidence=v1; definition-sha256=b0c5c7eac1cebd97a444c8321c184da087193670732e19682190d1f059dae84e; exit=0; EXPECT=matched; output-sha256=f53152b7dd38c38321bd6862aaa586093f3472d03213062e6b8a1e21e2efa731; output-bytes=11498; shell=C:\Windows\system32\cmd.exe; cwd=C:\Users\ZYZ\Documents\Codex\2026-11-29\w\work\lifeos\app; path=94f9b8ba3b63/31 entries

- [x] G3: startup cache, account scoping, background session validation, and resume policy are covered
  CHECK: flutter test test/startup_cache_test.dart
  EXPECT: All tests passed!
  EVIDENCE: automatic-evidence=v1; definition-sha256=35faac9d49d4c79601bb044153ee8038eb4db04c6ba5adc5cb48a975e7654411; exit=0; EXPECT=matched; output-sha256=136c188f0fb0eaffbea017f3511f271c4341525dfde0b65ffceb5cf896e35f73; output-bytes=571; shell=C:\Windows\system32\cmd.exe; cwd=C:\Users\ZYZ\Documents\Codex\2026-11-29\w\work\lifeos\app; path=94f9b8ba3b63/31 entries

- [x] G4: the Windows desktop target still builds
  CHECK: flutter build windows --debug
  EXPECT: Built build\windows\x64\runner\Debug\LifeOS.exe
  EVIDENCE: automatic-evidence=v1; definition-sha256=c2ac7a277cbe9b6e45241de685a957cf416c593fd5c06ec48e07fc6b1de2aac4; exit=0; EXPECT=matched; output-sha256=a3d703773d0a4968502e0fb47dc9d49524dac252ba86d47d2f7214256d9807e7; output-bytes=229; shell=C:\Windows\system32\cmd.exe; cwd=C:\Users\ZYZ\Documents\Codex\2026-11-29\w\work\lifeos\app; path=94f9b8ba3b63/31 entries

- [x] G5: the Android target still builds
  CHECK: flutter build apk --debug
  EXPECT: Built build\app\outputs\flutter-apk\app-debug.apk
  EVIDENCE: automatic-evidence=v1; definition-sha256=b29bd79b84c14f1af84e58c2a93cfaf4ed5e8728d71cd6b27090b0f9da52370b; exit=0; EXPECT=matched; output-sha256=417a77991f1d075e577a3dadec85a896f07b5d85142a2b891b3da5d453ccfcba; output-bytes=3399; shell=C:\Windows\system32\cmd.exe; cwd=C:\Users\ZYZ\Documents\Codex\2026-11-29\w\work\lifeos\app; path=94f9b8ba3b63/31 entries
