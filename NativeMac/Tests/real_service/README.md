# Native PDF real-service acceptance

Uses the real desktop Node server and its Python OCR/field detection sidecar, the actual Swift client, an isolated SQLite database and synthetic PDF/profile values. No production accounts, license activation or paid providers.

Prerequisites: macOS 14+, Xcode command-line tools, Node with pinned npm dependencies installed, Poppler, and a Python environment with the repo sidecar dependencies and pypdf. From a disposable checkout, build the server and renderer using the existing build scripts; the server must have its expected static directory. The real-service harness uses an ephemeral localhost port for each process and a fresh work directory.

```sh
npm ci
npm run build
NODE_ENV=test ./node_modules/.bin/tsx --test NativeMac/Tests/real_service/detector.test.ts
python3 NativeMac/Tests/real_service/verify.py
```

The runner retains isolated output/logs and a JSON receipt in its printed work directory. It proves a real three-document trial, profile autofill on the third eligible document, independent PDF value readback, preserved native field identity, rejected fourth upload and out-of-allowance form operations, and real detector endpoint responses. It does not establish paid activation or release readiness. See receipt.json for the observed M3 run and immutable donor source.
