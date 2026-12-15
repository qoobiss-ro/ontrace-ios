

1. Code Cleanup https://github.com/peripheryapp/periphery
   Command periphery scan --setup --retain-public --retain-assign-only-properties
2. Unify Camera for both id and face scan

## Version source of truth (full SDK)

**Qoobiss eID Reader** (NFC light mini-app) is a **separate App Store product** — different version line, TestFlight/Firebase distribute, not the full SDK XCFramework package.

**Local `sdkVersion`** is the source of truth for the Ontrace SDK version:

- [`release/version.properties`](../release/version.properties) → `sdkVersion`
- Optional packaging mirror: `Qoobiss_iOS_SDK/OntraceSDK.podspec` `spec.version` (when that sibling repo exists)

Before cutting a release, bump locally:

```bash
./release/00_bump_sdk_version.sh
```

Do not treat `internal_release/*` branch names as the published SDK version. See [`docs/release-versioning.md`](../docs/release-versioning.md) and [`release/README.md`](../release/README.md).

## How to publish a new version of the library

0. `./release/00_bump_sdk_version.sh` → `./release/01_draft_changelog.sh` (apply Unreleased via agent prompt), then branch/tag/wiki scripts for `--product sdk` as in `release/README.md`.
1. After Podfile changes: `pod install` in this repo (enables `BUILD_LIBRARY_FOR_DISTRIBUTION` on OpenTelemetry + SwiftProtobuf).
2. Run `scripts/framework_script.sh` — builds and copies into `Qoobiss_iOS_SDK/Framework/`:
   - `QoobissCoreIdentificationSDK.xcframework`, `NFCSDK.xcframework`
   - `OpenTelemetryApi` / `OpenTelemetrySdk` / `OpenTelemetryProtocolExporterCommon` / `OpenTelemetryProtocolExporterHttp`
   - `SwiftProtobuf.xcframework`  
   (`Lottie` + `OpenSSL` stay as existing vendor binaries.)  
   Ship matching vendor binaries only (avoids dyld Symbol not found).
   - API host is compile-time (`BaseURL`): default `--env prod`; use `--env staging` (`eu-apistg-ontrace.qoobiss.com`) or `--env qa` when needed.
3. If using the sibling packaging repo: ensure `OntraceSDK.podspec` `vendored_frameworks` lists all of the above and version matches the release (step 0).
4. Smoke-test the Example / host app against the new Framework binaries.
5. Distribute the XCFramework package (and Flutter plugin packaging, if applicable) via your usual non-Trunk channel.
