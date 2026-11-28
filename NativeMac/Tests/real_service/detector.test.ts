import assert from "node:assert/strict";
import { createServer } from "node:http";
import { once } from "node:events";
import { test } from "node:test";

test("all detector routes replay complete multipart bytes after transient failure", async () => {
  const pdf = Buffer.from("%PDF-1.4\nSMAT_NATIVE_RETRY_FIXTURE\n%%EOF");
  const calls = new Map<string, Buffer[]>();
  const server = createServer(async (req, res) => {
    if (req.url === "/health") {
      res.setHeader("Content-Type", "application/json");
      res.end(JSON.stringify({ status: "healthy" }));
      return;
    }
    const chunks: Buffer[] = [];
    for await (const chunk of req) chunks.push(Buffer.from(chunk));
    const path = req.url || "";
    const seen = calls.get(path) || [];
    seen.push(Buffer.concat(chunks)); calls.set(path, seen);
    res.setHeader("Content-Type", "application/json");
    if (seen.length === 1) { res.statusCode = 503; res.end("{}"); return; }
    res.end(JSON.stringify({ fields: [], pageCount: 1, detectionMethod: "opencv", processingTimeMs: 1 }));
  });
  // This test runs in a separate process: module configuration is captured
  // at import time, so the test must import only after choosing its port.
  server.listen(0, "127.0.0.1");
  await once(server, "listening");
  const addr = server.address();
  assert(addr && typeof addr !== "string");
  try {
    process.env.NODE_ENV = "test";
    process.env.DETECTOR_SERVICE_URL = "http://127.0.0.1:" + addr.port;
    const { detectFormFields, detectCheckboxes, detectSignatureZones, mergeDetectedWithOCR } =
      await import("../../../server/fieldDetectorService.ts");
    const native = { id: "native", acroName: "First Name", label: "First Name",
      type: "text" as const, page: 1, bbox: [10, 20, 40, 5], confidence: 95 };
    const base = { fieldType: "checkbox" as const, page: 0, confidence: .8 };
    const merged = mergeDetectedWithOCR([
      { ...base, bbox: [.2, .21, .01, .01] },
      { ...base, bbox: [.1, .2, .4, .05] },
      { ...base, page: 1, bbox: [.1, .2, .4, .05] },
      { ...base, page: 1, bbox: [.1, .2, .4, .05] },
      { ...base, bbox: [-.1, .2, .1, .1] },
    ], [native]);
    assert.equal(merged.length, 2);
    assert.deepEqual(merged[0], native);
    assert.equal(merged[1].page, 2);
    assert.deepEqual(merged[1].bbox, [10, 20, 40, 5]);
    assert.equal(new Set(merged.map(f => f.id)).size, merged.length);
    await Promise.all([detectFormFields(pdf), detectCheckboxes(pdf), detectSignatureZones(pdf)]);
    for (const path of ["/detect/fields", "/detect/checkboxes", "/detect/signatures"]) {
      const requests = calls.get(path);
      assert.equal(requests?.length, 2, path);
      for (const body of requests || []) assert(body.includes(pdf), path);
    }
  } finally {
    server.closeAllConnections();
    await new Promise<void>(resolve => server.close(() => resolve()));
  }
});
