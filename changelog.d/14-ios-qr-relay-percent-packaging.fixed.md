- **iOS:** Adopt strict `TransferCode::from_qr` scanning via
  `totaldrop_mobile_parse_qr_code_json`, add relay-specific URL validation via
  `totaldrop_mobile_validate_relay_url_json` in `IOSSettingsStore`, switch
  progress percentages to CLDR `totaldrop_l10n::Strings::percent`, isolate
  XCFramework checksums in `dist/XCFramework.SHA256SUMS`, and clean up
  generated `TotalDropIOS.xcodeproj` after `tools/build-ios-app.sh` (#14).
