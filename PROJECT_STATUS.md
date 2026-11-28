# Iraq Network Monitor — Active Build and Release Status

Last repository audit: 2026-11-28 (Asia/Baghdad).

This is the canonical hand-off document for future development sessions. The public repository below is the active application source, CI, signing, and production-release path. Do not switch production builds to another repository or create a parallel release path without an explicit migration plan.

## Active repository

- Repository: `loudply0-eng/iraq-network-monitor-builder`
- Default branch: `main`
- Audited application source commit: `17d15162ad0cfa91729dc13f4a9ffb839657ad52` (2026-11-28; merged source for `1.0.38+41`).
- App version recorded in `pubspec.yaml`, `release_notes.json`, and `changelog.json`: `1.0.38+41`.
- Android application ID: `com.example.abrj_iraq`.
- Flutter SDK: `3.50.0`, pinned to official source commit `ab2912035e160d9cad6306df307576da6128ebdb`.
- Java: 17.
- All active CI/build/release operations are intended to run from this public repository. The private repository's Actions quota was exhausted; do not trigger its workflows or move builds back there.

## Confirmed release history

### Current production release — 1.0.38+41

- Public builder Actions run #251, run ID `46180850904`, source commit `17d15162ad0cfa91729dc13f4a9ffb839657ad52`.
- Completed successfully on 2026-11-28.
- PR #42 added a conservative Wi-Fi security advisor based on Android scan capabilities, with Arabic/English labels and practical guidance for WPA3, WPA2, WPA2/WPA3 transition, OWE, open networks, and legacy-weak WEP/WPA/TKIP. Unknown or missing capabilities remain unclassified; this is not a penetration test or a guarantee of router security.
- PR CI run #249 (run ID `46180410476`) passed Flutter analysis, all widget/unit tests, the unsigned ARM64 debug APK build, identity checks, and debug-artifact upload before merge.
- The trusted production run passed Flutter analysis and tests, release gating, original Android keystore and production-certificate validation, separate OTA signing-key validation, signed release APK build, APK signer identity verification, Ed25519 manifest signing, SFTP publication, public manifest/signature verification, and downloaded APK SHA-256 verification from both public paths.
- APK filename: `iraq-network-monitor-1.0.38-41.apk`.
- APK artifact: `iraq-network-monitor-release-251` (23,994,675 bytes; Actions artifact ID `15277543409`).
- Published direct APK: `https://mahmoudaljuorany.store/iraq-network-monitor-1.0.38-41.apk`.
- Published app-specific OTA APK: `https://mahmoudaljuorany.store/updates/iraq-network-monitor/iraq-network-monitor-1.0.38-41.apk`.
- Legacy manifest: `https://mahmoudaljuorany.store/version.json`.
- App-specific manifest: `https://mahmoudaljuorany.store/updates/iraq-network-monitor/version.json`.
- App-specific Ed25519 signature: `https://mahmoudaljuorany.store/updates/iraq-network-monitor/version.json.sig`.
- Published APK SHA-256: `b2a8d1f845cd794a32f58f0d8e7a3738c903dda4961c0a44c1bec17547b5267c`.
- APK certificate SHA-256: `f29ff0e87eabbe89ce0664727652e870eddca3acbfbfe9fab18505e0340b62b8` (matches the established production certificate).
- SFTP publication succeeded; the workflow downloaded both public APK copies and verified that their SHA-256 matches the signed build, compared the published legacy/app-specific manifests and signature bytes, and verified the Ed25519 signature. Optional public changelog endpoints still returned HTTP 404; the canonical changelog remains in this GitHub repository.
- Treat run #251 as the current confirmed production release.

### Previous production release — 1.0.37+40

### Previous production release — 1.0.37+40

- Public builder Actions run #242, run ID `46177732018`, source commit `87dac7d77fa7e4e2434962fc422eee50aa1ad92f`.
- Completed successfully on 2026-11-28.
- PR #41 added a connected-Wi-Fi snapshot using Android `ConnectivityManager` and `WifiInfo`, including available SSID, band, frequency, channel, RSSI, Wi-Fi standard, negotiated TX/RX link rates, and default gateway.
- The connection snapshot detects an underlying Wi-Fi network when a VPN is the active default route. Unavailable and Android sentinel values remain null; a connected state is preserved when optional radio metrics are unavailable.
- TX/RX values are explicitly phone-to-router Wi-Fi link rates, not measured internet throughput.
- PR CI run #241 (run ID `46177205110`) passed Flutter analysis, all tests, and the unsigned ARM64 debug APK build before merge.
- The trusted production run passed Flutter analysis and tests, release gating, original Android keystore validation, separate OTA signing-key validation, signed release APK build, APK signer identity verification, Ed25519 manifest signing, SFTP publication, public manifest/signature verification, and downloaded APK SHA-256 verification from both public paths.
- APK filename: `iraq-network-monitor-1.0.37-40.apk`.
- APK artifact: `iraq-network-monitor-release-242` (23,994,876 bytes).
- Published direct APK: `https://mahmoudaljuorany.store/iraq-network-monitor-1.0.37-40.apk`.
- Published app-specific OTA APK: `https://mahmoudaljuorany.store/updates/iraq-network-monitor/iraq-network-monitor-1.0.37-40.apk`.
- Legacy manifest: `https://mahmoudaljuorany.store/version.json`.
- App-specific manifest: `https://mahmoudaljuorany.store/updates/iraq-network-monitor/version.json`.
- App-specific Ed25519 signature: `https://mahmoudaljuorany.store/updates/iraq-network-monitor/version.json.sig`.
- Published APK SHA-256: `81c3193a427946a304de7e85d2c783b655fff23b81bb8d1f368a8f96a0b5dc34`.
- APK certificate SHA-256: `f29ff0e87eabbe89ce0664727652e870eddca3acbfbfe9fab18505e0340b62b8` (matches the established production certificate).
- SFTP publication succeeded and the workflow verified the published manifest/signature and APK downloads. Optional public changelog endpoints still returned HTTP 404; the canonical changelog remains in this GitHub repository.
- Treat run #242 as superseded by production release 1.0.38+41; retain it as the previous confirmed production release.

### Previous production release — 1.0.36+39

- Public builder Actions run #231, run ID `46173791758`, source commit `0538624aa10f00b0da1233045012aa5b17f04be7`.
- Completed successfully on 2026-11-28.
- PR #40 replaced the fixed scan delay with Android's `SCAN_RESULTS_AVAILABLE_ACTION` completion broadcast and a 10-second timeout.
- Scan outcomes distinguish disabled Wi-Fi, rejected requests, fresh results, completed-but-unchanged results, and timeout/cached-result cases.
- The native scan receiver and timeout are cleaned on success, failure, timeout, and Activity destruction. Regression tests cover all scan outcome states.
- PR CI run #230 (run ID `46173318166`) passed Flutter analysis, widget/unit tests, and the unsigned ARM64 debug APK build before merge.
- The trusted production run passed Flutter analysis and tests, release gating, original Android keystore and separate OTA key validation, signed APK build, signer identity verification, Ed25519 manifest signing, SFTP publication, and public APK/manifest/signature verification.
- APK filename: `iraq-network-monitor-1.0.36-39.apk`.
- APK artifact: `iraq-network-monitor-release-231` (23,969,150 bytes).
- Published direct APK: `https://mahmoudaljuorany.store/iraq-network-monitor-1.0.36-39.apk`.
- Published app-specific OTA APK: `https://mahmoudaljuorany.store/updates/iraq-network-monitor/iraq-network-monitor-1.0.36-39.apk`.
- Published APK SHA-256: `3e61fc6ffe12d7937c3d0475c7538ff7464ec520ccee4a8174ab81e653693b34`.
- APK certificate SHA-256 matches the established production certificate fingerprint.
- Optional public changelog endpoints returned HTTP 404; the canonical changelog remains in this repository.

### Previous production release — 1.0.35+38

- Public builder Actions run #221, run ID `46165120625`, source commit `059346b9ca60ecc9a3534d51b18804a97cee510e`.
- Completed successfully on 2026-11-28.
- PR #36 added Wi-Fi standard identification from Android's `ScanResult.wifiStandard` (API 30+), showing Wi-Fi 4/5/6/6E/7 and identifying WiGig separately. Older Android versions or unknown values display an unavailable label instead of a guessed generation.
- The Wi-Fi analyzer now distinguishes WPA2/WPA3 personal and enterprise, WPA2/WPA3 transition, OWE, WEP, legacy WPA, open networks, and unavailable/unknown capability data.
- Regression tests specifically ensure Wi-Fi 6E is distinguished from Wi-Fi 6 by the observed band and that legacy WPA-PSK is not misclassified as WPA2.
- PR CI run #219 (run ID `46164633010`) passed Flutter analysis, all widget/unit tests, and the unsigned ARM64 debug APK build before merge.
- The trusted production run passed Flutter analysis and tests, release gating, original Android keystore validation, separate OTA signing-key validation, signed release APK build, APK signer identity verification, Ed25519 manifest signing, SFTP publication, public manifest/signature byte comparison, public Ed25519 signature verification, and SHA-256 verification of the APK downloaded from both public paths.
- APK filename: `iraq-network-monitor-1.0.35-38.apk`.
- APK artifact: `iraq-network-monitor-release-221` (23,966,528 bytes).
- Published direct APK: `https://mahmoudaljuorany.store/iraq-network-monitor-1.0.35-38.apk`.
- Published app-specific OTA APK: `https://mahmoudaljuorany.store/updates/iraq-network-monitor/iraq-network-monitor-1.0.35-38.apk`.
- Legacy manifest: `https://mahmoudaljuorany.store/version.json`.
- App-specific manifest: `https://mahmoudaljuorany.store/updates/iraq-network-monitor/version.json`.
- App-specific Ed25519 signature: `https://mahmoudaljuorany.store/updates/iraq-network-monitor/version.json.sig`.
- Published APK SHA-256: `7549ddb5c66f535a3fa1261012006f875346d52eb8d24115250ce6e388c92c28`.
- APK certificate SHA-256: `f29ff0e87eabbe89ce0664727652e870eddca3acbfbfe9fab18505e0340b62b8` (matches the established production certificate).
- The SFTP publication and public APK/manifest/signature verification all passed. The workflow uploaded changelog.json through SFTP, but both public changelog URLs returned HTTP 404; this optional check was non-blocking. README therefore links to the canonical changelog.json in this GitHub repository instead of presenting a broken server URL.
- Treat run #221 as the current confirmed production release.

### Previous production release — 1.0.34+37

- Public builder Actions run #214, run ID `46164282684`, source commit `083e9d83d0b53dacaaa0ad17f8fce55f113af5e2`.
- Completed successfully on 2026-11-28.
- PR #35 fixed the Wi-Fi channel recommendation crash caused by sorting immutable lists and added a testable bandwidth-aware analyzer.
- Wi-Fi channel overlap scoring uses signal strength, reported channel width, and Android's wide-channel centre frequencies; 80+80 MHz is represented as two independent segments, and 320 MHz is recognized.
- The recommended 2.4/5/6 GHz channels are constrained to the Iraq CMC WAS frequency allocations; 6 GHz PSC suggestions stay within 5945–6425 MHz, with DFS/TPC guidance for the relevant 5 GHz range.
- PR CI run #213 (run ID `46163672702`) passed Flutter analysis, all widget/unit tests, and the unsigned ARM64 debug APK build before merge.
- The trusted production run passed Flutter analysis and tests, release gating, original Android keystore validation, separate OTA signing-key validation, signed release APK build, APK signer identity verification, Ed25519 manifest signing, SFTP publication, public manifest/signature byte comparison, public Ed25519 signature verification, and SHA-256 verification of the APK downloaded from both public paths.
- APK filename: `iraq-network-monitor-1.0.34-37.apk`.
- APK artifact: `iraq-network-monitor-release-214` (23,963,988 bytes).
- Published direct APK: `https://mahmoudaljuorany.store/iraq-network-monitor-1.0.34-37.apk`.
- Published app-specific OTA APK: `https://mahmoudaljuorany.store/updates/iraq-network-monitor/iraq-network-monitor-1.0.34-37.apk`.
- Legacy manifest: `https://mahmoudaljuorany.store/version.json`.
- App-specific manifest: `https://mahmoudaljuorany.store/updates/iraq-network-monitor/version.json`.
- App-specific Ed25519 signature: `https://mahmoudaljuorany.store/updates/iraq-network-monitor/version.json.sig`.
- Published APK SHA-256: `562bd4db110258116be649aa0fbc889771e0613f7a4897d9a94383e4ed00e835`.
- APK certificate SHA-256: `f29ff0e87eabbe89ce0664727652e870eddca3acbfbfe9fab18505e0340b62b8` (matches the established production certificate).
- The SFTP publication and public APK/manifest/signature verification all passed. Optional public changelog endpoints returned HTTP 404 and were explicitly non-blocking; the workflow did not claim those public changelog copies were verified.
- Treat run #214 as the previous confirmed production release.

### Previous production release — 1.0.33+36

- Public builder Actions run #197, run ID `46161043243`, source commit `13ad8a0b732faf341b678dff63a2addbf8c018ad`.
- Completed successfully on 2026-11-28.
- PR #33 hardened UDP/DNS diagnostics: the service validates the echoed DNS question before accepting a response, separates local UDP socket/send failures from unanswered network probes, calculates DNS response loss only over attempts with a network outcome, and displays local transport failures separately.
- Regression tests cover mismatched transaction IDs and questions, malformed/empty question sections, DNS error responses, and loss calculations when local transport failures are present.
- PR CI run ID `46159530922` passed Flutter analysis, widget/unit tests, the ARM64 debug APK build, and artifact upload before merge.
- The trusted production run passed Flutter analysis and tests, release gating, original Android keystore validation, separate OTA signing-key validation, signed release APK build, APK signer identity validation, Ed25519 manifest signing, SFTP publication, public manifest/signature verification, and SHA-256 verification of the downloaded APK from both public paths.
- APK filename: `iraq-network-monitor-1.0.33-36.apk`.
- Published direct APK: `https://mahmoudaljuorany.store/iraq-network-monitor-1.0.33-36.apk`.
- Published app-specific OTA APK: `https://mahmoudaljuorany.store/updates/iraq-network-monitor/iraq-network-monitor-1.0.33-36.apk`.
- Legacy manifest: `https://mahmoudaljuorany.store/version.json`.
- App-specific manifest: `https://mahmoudaljuorany.store/updates/iraq-network-monitor/version.json`.
- App-specific Ed25519 signature: `https://mahmoudaljuorany.store/updates/iraq-network-monitor/version.json.sig`.
- APK certificate SHA-256: `f29ff0e87eabbe89ce0664727652e870eddca3acbfbfe9fab18505e0340b62b8` (matches the established production certificate).
- The workflow verified the published legacy and app-specific manifests, verified the published Ed25519 signature, downloaded the APK from both public paths, and confirmed both downloaded hashes match the signed build.
- Treat run #197 as a previous confirmed production release.

### Previous production release — 1.0.32+35

- Public builder Actions run #190, run ID `46158266448`, source commit `079caafe2e259355f05cd61450359070f5aa19ac`.
- Completed successfully on 2026-11-28.
- Added UDP/53 DNS response diagnostics against Cloudflare (`1.1.1.1`), Google (`8.8.8.8`), and Quad9 (`9.9.9.9`), with eight attempts per resolver, response time, DNS error counts, and DNS-response loss. This is not a general IP/ICMP packet-loss test.
- APK filename: `iraq-network-monitor-1.0.32-35.apk`.
- Published direct APK: `https://mahmoudaljuorany.store/iraq-network-monitor-1.0.32-35.apk`.
- Published app-specific OTA APK: `https://mahmoudaljuorany.store/updates/iraq-network-monitor/iraq-network-monitor-1.0.32-35.apk`.
- Published APK SHA-256: `8f6f9d59d7eded142062a42652eaf64dfb14109a1ccd001a55f1d3607f8605b5`.
- The production workflow validated the original signing certificate, signed and verified the app-specific Ed25519 manifest, and verified the SHA-256 of downloaded APKs from both public paths.
- Superseded by production release `1.0.33+36`; retained here as release history.

### Previous production release — 1.0.31+34

- Public builder Actions run #181, run ID `46155446810`, source commit `41269c4ed645f07429486ae9c37dbd8f050182fa`.
- Completed successfully on 2026-11-28.
- PR #30 added a consent-based internet speed test using Cloudflare edge endpoints for HTTP latency samples, download, and upload.
- Three transfer profiles are available: quick (7 MiB maximum), standard (30 MiB maximum), and detailed (75 MiB maximum); the user is asked for consent before any test traffic is sent, and the test can be cancelled.
- The results report median HTTP response time, adjacent-sample HTTP response variation, download/upload Mbps, byte totals, and test duration. HTTP response timing is not ICMP ping; the variation value is not a standardized ICMP/RFC jitter measurement or packet-loss test. Upload timing includes waiting for the Cloudflare response headers, so it can be lower than the raw uplink capacity.
- PR CI run #180 (run ID `46154805129`) passed Flutter analysis, unit/widget tests, and the CI-only unsigned Android debug build before merge.
- The trusted production run passed Flutter analysis and tests, release gating, original Android keystore validation, separate OTA signing-key validation, signed release APK build, APK signer identity validation, Ed25519 manifest signing, SFTP publication, public manifest/signature verification, and SHA-256 verification of the downloaded APK from both public paths.
- APK filename: `iraq-network-monitor-1.0.31-34.apk`.
- Published direct APK: `https://mahmoudaljuorany.store/iraq-network-monitor-1.0.31-34.apk`.
- Published app-specific OTA APK: `https://mahmoudaljuorany.store/updates/iraq-network-monitor/iraq-network-monitor-1.0.31-34.apk`.
- Legacy manifest: `https://mahmoudaljuorany.store/version.json`.
- App-specific manifest: `https://mahmoudaljuorany.store/updates/iraq-network-monitor/version.json`.
- App-specific Ed25519 signature: `https://mahmoudaljuorany.store/updates/iraq-network-monitor/version.json.sig`.
- Published APK SHA-256: `18487637f5acbde9c2b113676b6fb9607801664fefab34b1dbbac26ab2556695`.
- APK certificate SHA-256: `f29ff0e87eabbe89ce0664727652e870eddca3acbfbfe9fab18505e0340b62b8` (matches the established production certificate).
- The workflow verified the published manifest and signature bytes, verified the Ed25519 signature, downloaded the APK from both public paths, and confirmed both downloaded hashes match the signed build.
- Superseded by production release `1.0.33+36`; retained here as release history.

### Previous production release — 1.0.30+33

- Public builder Actions run #169, run ID `46115056661`, source commit `60231dfa3791a164d004bc6564b6ce6828821cf6`.
- Completed successfully on 2026-11-28.
- PR #28 added multi-endpoint TCP connection diagnostics for Cloudflare (`1.1.1.1:443`), Google (`8.8.8.8:443`), and Quad9 (`9.9.9.9:443`), with three attempts per endpoint.
- The diagnostic view reports successful/failed attempts, average/minimum/maximum TCP connection setup time, and average absolute difference between consecutive successful readings. This difference is a simple variability indicator, not a standardized jitter measurement. TCP connection setup time is not ICMP ping and is not a download/upload throughput test.
- PR CI run #168 (run ID `46107790168`) passed Flutter analysis, unit/widget tests, and the CI-only unsigned Android debug build before merge.
- The trusted production run passed Flutter analysis and tests, release gating, original Android keystore validation, separate OTA signing-key validation, signed release APK build, APK signer identity validation, Ed25519 manifest signing, SFTP publication, public manifest/signature verification, and downloaded APK SHA-256 verification from both public paths.
- APK filename: `iraq-network-monitor-1.0.30-33.apk`.
- Published direct APK: `https://mahmoudaljuorany.store/iraq-network-monitor-1.0.30-33.apk`.
- Published app-specific OTA APK: `https://mahmoudaljuorany.store/updates/iraq-network-monitor/iraq-network-monitor-1.0.30-33.apk`.
- Legacy manifest: `https://mahmoudaljuorany.store/version.json`.
- App-specific manifest: `https://mahmoudaljuorany.store/updates/iraq-network-monitor/version.json`.
- App-specific Ed25519 signature: `https://mahmoudaljuorany.store/updates/iraq-network-monitor/version.json.sig`.
- Published APK SHA-256: `52d330c9958ac4f4e1553efb511a7cbe3e3120bff7efad78127a16cf945e990a`.
- The workflow verified the established production APK certificate, the published app-specific Ed25519 manifest signature, and the APK SHA-256 downloaded from both public APK paths.
- Superseded by production release `1.0.31+34`; retained here as release history.

### Production release — 1.0.29+32

- Public builder Actions run #161, run ID `46104549770`, source commit `21d7710e6441af3e1b236baf729ea90b52e89ebb`.
- Completed successfully on 2026-11-28.
- PR #26 added time-filtered signal-history analytics and was merged after PR CI run #160 (run ID `46062099367`) passed Flutter analysis, widget/unit tests, and the CI-only unsigned debug build.
- The trusted production run passed Flutter analysis and tests, release gating, original Android keystore validation, separate OTA signing-key validation, signed release APK build, APK signer identity validation, Ed25519 manifest signing, SFTP publication, public manifest/signature verification, and downloaded APK SHA-256 verification from both public paths.
- APK filename: `iraq-network-monitor-1.0.29-32.apk`.
- APK size: approximately 51.0 MB.
- Published direct APK: `https://mahmoudaljuorany.store/iraq-network-monitor-1.0.29-32.apk`.
- Published app-specific OTA APK: `https://mahmoudaljuorany.store/updates/iraq-network-monitor/iraq-network-monitor-1.0.29-32.apk`.
- Legacy manifest: `https://mahmoudaljuorany.store/version.json`.
- App-specific manifest: `https://mahmoudaljuorany.store/updates/iraq-network-monitor/version.json`.
- App-specific Ed25519 signature: `https://mahmoudaljuorany.store/updates/iraq-network-monitor/version.json.sig`.
- Published APK SHA-256: `18f635126a0e0ddbd46a7ff4c4c09cefeab330b1195dbf876a4ceb1761f1bf32`.
- The APK certificate matched the established production certificate fingerprint below. The workflow also verified the signed app-specific manifest and downloaded APK hashes from both public paths.
- Superseded by production release `1.0.30+33`; retained here as release history.

### Production release — 1.0.28+31

- Public builder Actions run #148, run ID `46055474146`, source commit `caa01f557828f3598d4cd10081209c1d5ea8cde3`.
- Completed successfully on 2026-11-27.
- The run passed Flutter analysis and tests, the release gate, original Android keystore validation, separate OTA signing-key validation, signed release APK build, APK signer identity validation, Ed25519 manifest signing, SFTP publication, and public download/manifest verification.
- APK filename: `iraq-network-monitor-1.0.28-31.apk`.
- APK size: approximately 50.9 MB.
- Published direct APK: `https://mahmoudaljuorany.store/iraq-network-monitor-1.0.28-31.apk`.
- Published app-specific OTA APK: `https://mahmoudaljuorany.store/updates/iraq-network-monitor/iraq-network-monitor-1.0.28-31.apk`.
- Legacy manifest: `https://mahmoudaljuorany.store/version.json`.
- App-specific manifest: `https://mahmoudaljuorany.store/updates/iraq-network-monitor/version.json`.
- App-specific Ed25519 signature: `https://mahmoudaljuorany.store/updates/iraq-network-monitor/version.json.sig`.
- Published APK SHA-256: `0ac456daaae8447a216bacfcd451057344714458eee64689a8f0b7ea3010d6f3`.
- The APK certificate matched the established production certificate fingerprint below. The workflow also verified the signed manifest and downloaded APK hashes from both public paths.
- Superseded by production release `1.0.29+32`; retained here as release history.

### CI run for the release change — not a release

- Public builder Actions run #147, run ID `46052313302`, pull request #23.
- Completed successfully as a pull-request CI run.
- This run performed CI/debug validation only; it did not build or publish a production-signed release APK.

### Previous production release — 1.0.27+30

- Public builder Actions run #119, run ID `45017175457`, source commit `05cb09f61d565ca1abffd85b8078d7d9fa794767`.
- Completed successfully on 2026-11-22.
- Superseded by production release `1.0.28+31`.

## Current release pipeline behavior

The workflow `.github/workflows/build.yml` is the canonical release workflow.

1. It checks out this repository and installs the pinned Flutter SDK and Java 17.
2. It runs `flutter pub get --enforce-lockfile`, `flutter analyze --no-fatal-infos`, and `flutter test --reporter expanded`.
3. For trusted pushes/dispatches on `main`, it compares the app version against the public production `version.json`. A same or older version is not released unless an explicit repair-publish dispatch is requested.
4. For a real release, it retrieves the original Android signing key from GitHub Actions secrets, validates the established production certificate, and validates the separate Ed25519 OTA private key against the configured public-key repository variable.
5. It builds the signed APK with obfuscation and split debug information, verifies the APK signing certificate, and stores a short-retention Actions artifact.
6. It generates both a legacy-compatible manifest and a dedicated app-specific OTA manifest, signs the dedicated manifest with Ed25519, and publishes APK/manifests over restricted SFTP when all required SFTP secrets are configured.
7. It verifies the published manifest/signature bytes and checks the SHA-256 of the APK downloaded from both public paths.

A green CI run does not necessarily mean a new signed APK was built or published. Always inspect the release-gate, signing, APK-build, SFTP, and public-verification steps separately.

## Release identity and signing invariants

- Android application ID: `com.example.abrj_iraq`.
- Established production APK certificate SHA-256 (hex, no separators):
  `f29ff0e87eabbe89ce0664727652e870eddca3acbfbfe9fab18505e0340b62b8`.
- Never regenerate, replace, or rotate the original Android keystore as part of ordinary app development.
- The Android APK signing key and the Ed25519 OTA manifest signing key are distinct and must remain separate.
- Secret names referenced by the canonical workflow include:
  - `ANDROID_KEYSTORE_BASE64`
  - `ANDROID_KEYSTORE_PASSWORD`
  - `ANDROID_KEY_ALIAS`
  - `ANDROID_KEY_PASSWORD`
  - `MONITOR_UPDATE_PRIVATE_KEY_PEM`
  - `UPDATE_SFTP_HOST`
  - `UPDATE_SFTP_PORT`
  - `UPDATE_SFTP_USER`
  - `UPDATE_SFTP_PRIVATE_KEY`
  - `UPDATE_SFTP_KNOWN_HOSTS`
  - `UPDATE_SFTP_PATH`
- The public key for OTA validation is stored as repository variable `MONITOR_UPDATE_PUBLIC_KEY_BASE64`.
- Never write secret values, private keys, passwords, tokens, or keystore data to the repository, issue comments, logs, or chat.

## Implemented application features

The current audited application source includes:

### Cellular and Wi-Fi monitoring
- Cellular signal and radio data: RSRP, RSRQ, RSSI, SINR, band/channel identifiers, cell identity, serving and neighboring cells, and SIM details where Android/device support exposes them.
- Wi-Fi analyzer with nearby scan results, freshness/completion status, Iraq-aware channel suggestions, channel-width/centre-frequency overlap estimates, and Wi-Fi 4/5/6/6E/7 identification when Android API 30+ exposes the standard. The color-coded Wi-Fi security advisor classifies WPA3 as strong, WPA2 as protected, transition mode and OWE separately, and open/WEP/legacy WPA/TKIP as weak, with Arabic/English guidance. Weak legacy capabilities take precedence over newer advertised modes; missing or unknown scan data remains unclassified. This is a scan-capability assessment, not a penetration test or security guarantee. Android permissions, OEM behavior, API level, and scan throttling affect available results.
- Connected-Wi-Fi diagnostics using Android ConnectivityManager/WifiInfo: SSID where exposed, band, frequency, channel, RSSI, Wi-Fi standard, negotiated TX/RX radio link rates, and default gateway. A VPN active route is checked for its underlying Wi-Fi network; radio link rates are not presented as internet throughput.
- Optional in-app alerts, while the app is open, for signal loss/degradation, cell changes, and 5G detection.
- Configurable RSRP weak-signal alert threshold from `-120` to `-90 dBm`, with default `-110 dBm`, saved across app restarts.
- A 5 dB hysteresis rule to reduce repeated weak-signal alerts from small fluctuations.
- LTE EARFCN/channel calculations and field tools.

### Mapping and field measurements
- Street, satellite, and terrain map layers with map attribution.
- GPS measurement route and signal heatmap.
- Signal history and measurement records.
- Signal-history analytics with 15-minute, 1-hour, and all-history filters; reading count; valid-sample counts; average, weakest, and strongest RSRP; average SINR; and distinct-cell count. Missing/invalid measurements are excluded rather than estimated.
- CSV copy/export and KML export for Google Earth.
- Path-loss measurement and multi-endpoint TCP diagnostics against Cloudflare (`1.1.1.1:443`), Google (`8.8.8.8:443`), and Quad9 (`9.9.9.9:443`), with three attempts per endpoint and per-endpoint average/min/max plus a simple consecutive-reading variation indicator. These TCP setup measurements are not ICMP ping, standardized jitter, packet-loss, or throughput measurements.
- Consent-based internet speed test using Cloudflare for HTTP response timing, download, and upload, with three user-selected transfer caps (7/30/75 MiB), live progress, and cancellation. HTTP response-time variation is descriptive only, not standards-based jitter or packet loss.

### User interface and app maintenance
- Arabic and English UI.
- Dark/light themes and selectable accent colors.
- Dedicated Network, Map, History, and Tools sections.
- Settings, About page, and in-app change history.
- In-app update check and automatic update notification.

### Secure OTA updates
- Dedicated signed update channel.
- Ed25519 signature verification and SHA-256 verification.
- APK signer-certificate identity checks before installation.
- Rejection of manifest redirects and oversized responses/downloads.
- Resumable APK downloads after transient network failures.
- Regression tests for malformed/invalid signed update manifests.

Device-dependent cellular fields are not guaranteed on every Android build, modem, handset, or carrier. Preserve truthful availability indicators and do not claim unsupported radio readings.

## Build and source-control hygiene

- Documentation-only pushes to `main` should not start Android build jobs; the workflow filters `PROJECT_STATUS.md`, `README.md`, `SECURITY.md`, and `docs/**` on `push`. Pull-request checks remain enabled for every PR so the required `build` status is never left pending.
- Every pull request still runs Flutter dependency resolution, static analysis, and widget tests. A pull request runs the Gradle debug APK build and uploads a debug artifact only when application sources, tests, Android configuration, assets, or dependency/analyzer files change.
- Newer pull-request commits supersede and cancel older pull-request checks; this cancellation policy does not apply to trusted `main` release builds.
- Keep application code, Android configuration, tests, dependency locks, and workflow changes under CI.
- Pull requests must be built without production signing or deployment secrets.
- Do not use force-publish as a substitute for fixing a source/version mismatch.
- Keep `pubspec.yaml`, `release_notes.json`, and `changelog.json` synchronized for each real app release.
- Increment the app version/build number only for a reviewed app change or a deliberately approved repair release.
- Before claiming an update can install over an existing app, verify the package ID and production signing certificate; preserve existing app data and settings.
- Avoid redundant builds of an already-published version. A tests-only success is not an APK release.

## Next engineering priorities

1. Continue development, CI, signing, and production releases exclusively through this public repository.
2. Preserve the Android application ID, established Android production certificate, and separate Ed25519 OTA signing key.
3. Validate the Wi-Fi security advisor on physical Android devices across OEMs and API levels, checking WPA3, WPA2, transition mode, OWE, open networks, WEP/WPA/TKIP precedence, and cases where scan capabilities are missing. The advisor reports advertised scan capabilities only; do not present it as a router penetration test or safety guarantee.
4. Validate Wi-Fi security metadata on physical Android devices across OEM versions and API levels; scan-capability strings are vendor/API dependent and are not a penetration test.
5. Resolve why SFTP uploads of `changelog.json` are not exposed at either public changelog URL (both currently return HTTP 404), while keeping the GitHub changelog as the canonical fallback until public paths are verified.
6. Continue device-level checks for 6 GHz channel visibility, scan throttling, VPN-underlying-network detection, and connected link-rate reporting. Do not equate the phone-to-router link rate with internet throughput.
7. Review and merge the refreshed CODEOWNERS coverage PR #20 after its current-head CI check succeeds, without changing signing or deployment secrets.
8. Update README and this status file after each confirmed production release, and verify APK identity, Ed25519 manifest signature, and both public APK hashes before calling a release complete.

## Resume instructions

At the start of a new development chat, read this file and then inspect live `main`, `pubspec.yaml`, `release_notes.json`, `changelog.json`, the latest Actions runs, and both public update manifests. Continue from the live repository state. Do not ask the user to re-explain existing features, do not rebuild the older private snapshot, and do not publish a test APK.
