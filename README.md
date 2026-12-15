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

> **Status: Standalone Split Bootstrap** — This repository isolates **TotalDrop for iOS** out of [`totaldrop-app/totaldrop-ios-tvos`](https://github.com/totaldrop-app/totaldrop-ios-tvos) so ownership, CI, packaging, and contributor assignment stay cleanly separated. While open PRs in `totaldrop-app/totaldrop-ios-tvos` complete co-maintainer review, code migration is tracked via Issues and the [TotalDrop Organization Kanban Board](https://github.com/orgs/totaldrop-app/projects/1).

## Scope & Architecture

- **Category:** Apple Mobile
- **Technology Stack:** Swift 6, SwiftUI, Share Extension, BGContinuedProcessingTask, Rust C ABI XCFramework (`totaldrop-core`)
- **Cryptographic Boundary:** All cryptography (`CPace`, `Noise XXpsk3` + `ML-KEM-768`, `ChaCha20-Poly1305 STREAM`, `BLAKE3`, Ghost Ring `Ed25519 + ML-DSA-65`) and wire parsing reside strictly in [`totaldrop-core`](https://github.com/totaldrop-app/totaldrop-core) with `unsafe_code = "forbid"`.
- **35-Language Parity:** User-facing text derives from [`totaldrop-core/l10n/`](https://github.com/totaldrop-app/totaldrop-core/tree/main/l10n) (including 4 RTL languages: `ar`, `fa`, `he`, `ur`).
- **License:** `GPL-3.0-or-later` (verified automatically via REUSE 3.3 and `./tools/check-spdx.sh`).

## Isolated Targets & Sub-Platforms

- `subplatforms/ios-ipa/arm64`
- `subplatforms/ios-ipa/sim-arm64`
- `subplatforms/ios-ipa/sim-x86_64`

See [`subplatforms/README.md`](subplatforms/README.md) for isolation rules (`SOURCE_DATE_EPOCH`, `SHA256SUMS`, and Sigstore provenance).

## Roadmap & Active Milestones

1. Migrate iOS SwiftUI app, Share Extension, XCFramework bridge, and 35-language `Localizable.xcstrings` from `totaldrop-ios-tvos` once pending PRs land.
2. Pin immutable `core-vX.Y.Z` tag and verify 100% GREEN macOS-15 Simulator & XCFramework CI.
3. Complete App Store Connect signing, TestFlight beta, and PrivacyInfo.xcprivacy verification.

## Contributing & Governance

- All issues, pull requests, commit messages, and reviews run **100% in English** ([ADR 0019](https://github.com/totaldrop-app/totaldrop-core/blob/main/docs/decisions/0019-english-by-default.md)).
- Direct pushes to `main` are forbidden; every change starts from an English Issue and merges via a rebase Pull Request with green `CI` and Co-Maintainer approval (`@ozdil` / `@sadikkuzu`).
- Read [`AGENTS.md`](AGENTS.md), [CONTRIBUTING.md](https://github.com/totaldrop-app/.github/blob/main/CONTRIBUTING.md), [GOVERNANCE.md](https://github.com/totaldrop-app/.github/blob/main/GOVERNANCE.md), and [SECURITY.md](https://github.com/totaldrop-app/.github/blob/main/SECURITY.md).
