# Gates: release update publication

OWNS: pubspec.yaml, GATES-release.md

Scope: Build signed release packages for version 1.2.2+8, stage them in the production update directory with a valid manifest, and deploy the new backend that serves the update endpoint.

- [x] G0: the acceptance ledger is structurally valid
  CHECK: node C:/Users/ZYZ/.agents/skills/unlazy/scripts/gate-lint.mjs GATES-release.md
  EXPECT: LINT OK
  EVIDENCE: automatic-evidence=v1; definition-sha256=632f054c3d6510349992d3e0ab5128a7fea3ed10ab1f033e571f5e8e228a94c1; exit=0; EXPECT=matched; output-sha256=48630b7361dd44ee870917b12c3d19b9d7bdea738aaca16bb04d4cab83b772d2; output-bytes=8; shell=C:\Windows\system32\cmd.exe; cwd=C:\Users\ZYZ\Documents\Codex\2026-11-29\w\work\lifeos\app; path=94f9b8ba3b63/31 entries

- [x] G1: Dart static analysis reports no issues
  CHECK: flutter analyze
  EXPECT: No issues found!
  EVIDENCE: automatic-evidence=v1; definition-sha256=def4733d44e1b7c2406874433590e3d5501747f52462a5c0701134d34ced6732; exit=0; EXPECT=matched; output-sha256=b93adb749369a7e650fae40a4bc53055d1b2530bc386dfd2074096fd4c158fdc; output-bytes=200; shell=C:\Windows\system32\cmd.exe; cwd=C:\Users\ZYZ\Documents\Codex\2026-11-29\w\work\lifeos\app; path=94f9b8ba3b63/31 entries

- [x] G2: the complete Flutter test suite passes
  CHECK: flutter test
  EXPECT: All tests passed!
  EVIDENCE: automatic-evidence=v1; definition-sha256=b0c5c7eac1cebd97a444c8321c184da087193670732e19682190d1f059dae84e; exit=0; EXPECT=matched; output-sha256=7ceef9a539f94242224d68039e8d6f8315ebbb9dfe764895e4bf556fd14b7d45; output-bytes=11347; shell=C:\Windows\system32\cmd.exe; cwd=C:\Users\ZYZ\Documents\Codex\2026-11-29\w\work\lifeos\app; path=94f9b8ba3b63/31 entries

- [x] G3: the release APK is signed by the existing upload certificate
  CHECK: powershell -NoProfile -Command "$new=(& 'D:\dev\android-sdk\build-tools\36.0.0\apksigner.bat' verify --print-certs 'build\app\outputs\flutter-apk\app-release.apk' 2>&1 | Select-String 'SHA-256 digest').Line; if($new -match '243151ed13e8ae4525eeb6e31e8106e3f8f6c970bc8ce3b964395716b5fe4f96'){'RELEASE_SIGNATURE_OK'}else{'RELEASE_SIGNATURE_BAD'}"
  EXPECT: RELEASE_SIGNATURE_OK
  EVIDENCE: automatic-evidence=v1; definition-sha256=3b62626916dfec67284fe20553e285b832c70f5be13100286ee2827120a74ecc; exit=0; EXPECT=matched; output-sha256=cf85b4d19b03ee13fb042757a1483f6678909ef094ed5e4a03afa7196f8857b7; output-bytes=22; shell=C:\Windows\system32\cmd.exe; cwd=C:\Users\ZYZ\Documents\Codex\2026-11-29\w\work\lifeos\app; path=94f9b8ba3b63/31 entries

- [x] G4: the Windows release build succeeds
  CHECK: flutter build windows --release
  EXPECT: Built build\windows\x64\runner\Release\LifeOS.exe
  EVIDENCE: automatic-evidence=v1; definition-sha256=6d226c9bed6415a4e1e9be8493a8661e4ceca878566dbb8f09caa951fcf04f02; exit=0; EXPECT=matched; output-sha256=968d4f512054221b8e2f01d00da55e963cf284cb690037b68caffa64f0daae2e; output-bytes=231; shell=C:\Windows\system32\cmd.exe; cwd=C:\Users\ZYZ\Documents\Codex\2026-11-29\w\work\lifeos\app; path=94f9b8ba3b63/31 entries

- [x] G5: the staged manifest validates both platforms and matches the package hashes
  CHECK: python C:/Users/ZYZ/Documents/Codex/2026-11-29/w/work/lifeos_src/tools/verify_release_manifest.py --data-dir C:/Users/ZYZ/AppData/Roaming/CherryStudio/Data/Agents/system/2026-11-24/0d98de81-6415-4454-80f1-671b7b3f452a/dist/LifeOS/data
  EXPECT: RELEASE_MANIFEST_OK
  EVIDENCE: automatic-evidence=v1; definition-sha256=741f71087c413db693fec9243fde35baef8cb71fb2310f619f964392c5f7902b; exit=0; EXPECT=matched; output-sha256=11771935a864761709571f3370177bab4088c41be7c940db1c450a0ccf222346; output-bytes=286; shell=C:\Windows\system32\cmd.exe; cwd=C:\Users\ZYZ\Documents\Codex\2026-11-29\w\work\lifeos\app; path=94f9b8ba3b63/31 entries

- [x] G6: the production server exposes the release route after deployment
  CHECK: powershell -NoProfile -Command "try { $c=Invoke-WebRequest 'http://127.0.0.1:8000/api/v1/releases/latest?platform=android' -UseBasicParsing -TimeoutSec 8; 'RELEASE_ROUTE_BAD_'+[int]$c.StatusCode } catch { $s=[int]$_.Exception.Response.StatusCode; if($s -eq 401){'RELEASE_ROUTE_OK'}else{'RELEASE_ROUTE_BAD_'+$s} }"
  EXPECT: RELEASE_ROUTE_OK
  EVIDENCE: automatic-evidence=v1; definition-sha256=0942d71424526c8cb87df0c4fdeefc3a8580ce0001be2e4b7536cdfec295e982; exit=0; EXPECT=matched; output-sha256=c2dbaf914d78228d779bf458ed734fccf75a2d8186fc879925609ba58a1fb612; output-bytes=18; shell=C:\Windows\system32\cmd.exe; cwd=C:\Users\ZYZ\Documents\Codex\2026-11-29\w\work\lifeos\app; path=94f9b8ba3b63/31 entries
