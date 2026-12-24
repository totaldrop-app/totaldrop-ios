<!-- SPDX-FileCopyrightText: 2026 The TotalDrop Contributors -->
<!-- SPDX-License-Identifier: GPL-3.0-or-later -->

<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/totaldrop-app/totaldrop/main/docs/assets/lockup-dark.svg">
  <img src="https://raw.githubusercontent.com/totaldrop-app/totaldrop/main/docs/assets/lockup-light.svg" alt="TotalDrop" width="220">
</picture>

# TotalDrop for iOS

**Native Swift 6 and SwiftUI iOS client and Share Extension over Rust totaldrop-core.**

[![CI](https://img.shields.io/github/actions/workflow/status/totaldrop-app/totaldrop-ios/ci.yml?branch=main&style=flat-square&label=CI&labelColor=09090B&color=27272E)](https://github.com/totaldrop-app/totaldrop-ios/actions/workflows/ci.yml)
[![License](https://img.shields.io/badge/license-GPL--3.0--or--later-27272E?style=flat-square&labelColor=09090B)](REUSE.toml)
[![Kanban](https://img.shields.io/badge/Kanban-Project%20%231-27272E?style=flat-square&labelColor=09090B)](https://github.com/orgs/totaldrop-app/projects/1)

[totaldrop.app](https://totaldrop.app) · [Organization Profile](https://github.com/totaldrop-app) · [Core Protocol & ADRs](https://github.com/totaldrop-app/totaldrop-core) · [Governance](https://github.com/totaldrop-app/.github/blob/main/GOVERNANCE.md)

</div>

---

> **Status: Migrated from `totaldrop-ios-tvos`** — This repository holds **TotalDrop for iOS**, split out of [`totaldrop-app/totaldrop-ios-tvos`](https://github.com/totaldrop-app/totaldrop-ios-tvos) at commit [`1e5672d`](https://github.com/totaldrop-app/totaldrop-ios-tvos/commit/1e5672d8513dc3383bd02701593cefa53cb908ff) with its git history preserved ([totaldrop-ios-tvos#19](https://github.com/totaldrop-app/totaldrop-ios-tvos/issues/19)). Work is tracked via Issues and the [TotalDrop Organization Kanban Board](https://github.com/orgs/totaldrop-app/projects/1).

## Scope & Architecture

- **Category:** Apple Mobile
- **Technology Stack:** Swift 6, SwiftUI, Share Extension, BGContinuedProcessingTask, Rust C ABI XCFramework (`totaldrop-core`)
- **Cryptographic Boundary:** All cryptography (`CPace`, `Noise XXpsk3` + `ML-KEM-768`, `ChaCha20-Poly1305 STREAM`, `BLAKE3`, Ghost Ring `Ed25519 + ML-DSA-65`) and wire parsing reside strictly in [`totaldrop-core`](https://github.com/totaldrop-app/totaldrop-core) with `unsafe_code = "forbid"`.
- **35-Language Parity:** User-facing text derives from [`totaldrop-core/l10n/`](https://github.com/totaldrop-app/totaldrop-core/tree/main/l10n) (including 4 RTL languages: `ar`, `fa`, `he`, `ur`).
- **License:** `GPL-3.0-or-later` for the app, SwiftUI package, bridge, and build scripts; `MIT OR Apache-2.0` for the vendored `crates/totaldrop-{core,crypto,proto,l10n}` and localization catalogs (verified automatically via REUSE 3.3 and `./tools/check-spdx.sh`).

## Architecture

| Component | Path | Responsibility |
| --- | --- | --- |
| Protocol, Crypto & Core (vendored) | `crates/totaldrop-{proto,crypto,core,l10n}` | CPace PAKE, QUIC + Noise `XXpsk3` + ML-KEM-768 hybrid handshake, STREAM AEAD chunk framing, BLAKE3 verification, and 35-language ICU localization (`MIT OR Apache-2.0`) |
| Safe Apple Mobile Bridge | `crates/totaldrop-apple-mobile-bridge` | `#![forbid(unsafe_code)]` Rust bridge: Universal Links `/r#<code>` routing, Share Extension App Group manifests (`group.app.totaldrop.ios`), `BGContinuedProcessingTask` checkpoints, and Dynamic Type `accessibility5` strings |
| Audited C ABI FFI | `crates/totaldrop-apple-mobile-ffi` | Thin C11 FFI staticlib boundary (26 `totaldrop_mobile_*` exports), async session runtime, and opaque-box E2E loopback & fault-injection suite (`e2e_loopback.rs`) |
| iOS SwiftUI & XcodeGen | `ui-swiftui-ios/` | Swift 6 `TotalDropIOS` (`SendView`, `ReceiveView`, QR scanner, `SettingsStore`, `BackgroundTransferLifecycle`, `TransferNotificationService`, Beam Drop mark), `ShareExtension`, opaque RGB `Assets.xcassets`, and XcodeGen `project.yml` |
| Physical iOS Target | `target-ios-arm64/` | `aarch64-apple-ios` build script, `Info.plist`, `ShareExtension-Info.plist`, `PrivacyInfo.xcprivacy`, entitlements, and `build-xcframework.sh` |
| ARM64 iOS Simulator | `target-ios-sim-arm64/` | `aarch64-apple-ios-sim` build unit for GitHub `macos-15` Apple Silicon runners |
| x86_64 iOS Simulator | `target-ios-sim-x86_64/` | `x86_64-apple-ios` simulator slice for Intel Macs and universal simulator binaries |
| Packaging & Release Docs | `subplatforms/ios-ipa/*`, `packaging/`, `docs/` | Isolated `ADR 0020` recipes (`macos-15`), 35-language App Store Connect listings, TestFlight release runbook (`docs/ios-testflight-release.md`), and App Review notes (`docs/app-store-review-notes.md`) |

The shared protocol crates are vendored from [`totaldrop-core`](https://github.com/totaldrop-app/totaldrop-core) so this repository builds and passes CI on its own.

## Verification

```bash
cargo fmt --all -- --check
cargo clippy --workspace --all-targets --locked -- -D warnings
cargo test --workspace --locked
cargo test --locked -p totaldrop-apple-mobile-ffi --test e2e_loopback
cargo deny check
python3 tools/check-versions.py
python3 tools/render-apple-mobile-assets.py --check
python3 tools/verify-xcframework.py --self-test
python3 tools/verify-ipa-artifact.py --self-test
python3 tools/generate-appstore-listings.py --check
python3 tools/check-ios-m2-ui.py
python3 tools/check-ios-m3-system.py
python3 tools/check-ios-m5-hardening.py
python3 tools/verify-subplatforms.py
./tools/check-spdx.sh
```

Assemble `TotalDropAppleMobileFFI.xcframework` and an unsigned deterministic `.ipa` on macOS 15+:

```bash
./target-ios-arm64/build-xcframework.sh
./tools/build-ios-app.sh --device-unsigned
```

## Isolated Targets & Sub-Platforms

- `subplatforms/ios-ipa/arm64`
- `subplatforms/ios-ipa/sim-arm64`
- `subplatforms/ios-ipa/sim-x86_64`

See [`subplatforms/README.md`](subplatforms/README.md) for isolation rules (`SOURCE_DATE_EPOCH`, `SHA256SUMS`, and Sigstore provenance).

## Roadmap & Active Milestones

1. ~~Migrate iOS SwiftUI app, Share Extension, C ABI FFI XCFramework, XcodeGen IPA pipeline, 35-language `Localizable.xcstrings` / App Store listings, and M1–M5 E2E hardening from `totaldrop-ios-tvos`.~~
2. ~~Sync vendored `totaldrop-core` crates to `0.2.0-beta.6` and wire 35-language receiver QR/camera keys.~~
3. ~~Complete remaining share/offer l10n keys (`receiveFilenameHidden`, `shareOpenAppManually`) and wire `ReceiveView`.~~
4. Apple Developer Program setup, EAR §742.15(b) notification, and TestFlight beta release (`docs/ios-testflight-release.md`).

## Contributing & Governance

- All issues, pull requests, commit messages, and reviews run **100% in English** ([ADR 0019](https://github.com/totaldrop-app/totaldrop-core/blob/main/docs/decisions/0019-english-by-default.md)).
- Direct pushes to `main` are forbidden; every change starts from an English Issue and merges via a rebase Pull Request with green `CI` and Co-Maintainer approval (`@ozdil` / `@sadikkuzu`).
- Read [`AGENTS.md`](AGENTS.md), [CONTRIBUTING.md](https://github.com/totaldrop-app/.github/blob/main/CONTRIBUTING.md), [GOVERNANCE.md](https://github.com/totaldrop-app/.github/blob/main/GOVERNANCE.md), and [SECURITY.md](https://github.com/totaldrop-app/.github/blob/main/SECURITY.md).
