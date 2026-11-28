# PdfEzFill native macOS migration candidate

SwiftUI/AppKit target for macOS 14+, not a release replacement. Current Electron packaging and distribution identities are unchanged.

Run python3 NativeMac/verify.py for isolated compilation, ad-hoc signing and fixture tests, or add --output /tmp/pdfezfill-native-test.app to create a separate local test bundle. The AICC tests require AICC_SERVER_SOURCE pointing to the pinned server and AICC_NODE_MODULES containing its locked dotenv dependency. No real provider operations are tested.

## Scope and remaining parity

PDFKit preview and named AcroForm widget inspection. Remaining: owned sidecar startup, encrypted profile migration, upload/autofill/generate/download through the existing entitlement gates, OCR, batch/signature/templates and licensed acceptance.

## Observed evidence

M3 Apple Swift SDK, 5/5 focused checks. Ad-hoc signed local test bundle opened a visible native window. Screenshot/AX-control interaction could not be verified. No Developer ID/notarization, TestFlight, full regression or production release claim.

## Provenance

Baseline: be43dc0ffaf0e8d64e6c7e3bb54d2b90a6ee22c1. Uses system SDKs and existing product contracts. Prior SMAT study and issue: https://github.com/jabbertones-cloud/fleet-ops/issues/168#issuecomment-7236804554. Full Lego provenance gate remains unestablished; no qualified new external source donor is claimed. See research-receipt.json.

## Native workflow expansion (November 28)

Native upload, profile autofill, field review, save, generate and export through the existing license-gated loopback API. Synthetic HTTP fixture only; no actual license activation, real desktop sidecar, OCR, signatures/templates/batch parity or production data tested.

Observed 20/20 (5 PDF inspection, 11 synthetic licensed HTTP, 4 independent fixture readback) via verify.py on M3. Not production parity.
