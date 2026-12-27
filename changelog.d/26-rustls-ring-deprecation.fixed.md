- **Core:** Allow the deprecated `rustls::crypto::ring::default_provider` at the
  two outer-TLS call sites in the vendored `totaldrop-core`, porting the
  monorepo #851 rationale, so Rust dependency bumps to `rustls` 0.23.49
  compile under `-D warnings` (#26).
