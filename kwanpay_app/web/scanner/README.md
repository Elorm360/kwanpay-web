# QR reader for the web app

Browsers without a built-in QR reader, which includes Safari, use this one.
`mobile_scanner` would load it from a public CDN; we serve our own copy, so no
outside site can change code that runs next to someone's wallet.

`zxing_reader.js` and `zxing_reader.wasm` are the unmodified files
`dist/iife/reader/index.js` and `dist/reader/zxing_reader.wasm` from the npm
package `zxing-wasm` 3.1.6 (MIT, see `LICENSE`). `test/web_scanner_test.dart`
checks they haven't changed.

When upgrading `mobile_scanner`, compare `zxingWasmVersion` in its
`web_library_versions.dart`. If it differs, take the files from that version
with `npm pack zxing-wasm@<version>` and update the hashes in the test.
