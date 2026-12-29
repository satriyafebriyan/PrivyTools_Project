import test from 'node:test';
import assert from 'node:assert/strict';
import { createProxyServer, hasDocxDocumentEntry } from './server.mjs';

function buildMinimalZipWithEntry(entryName) {
  const nameBuf = Buffer.from(entryName, 'utf8');
  // Minimal ZIP local file header (30 bytes) + filename
  const header = Buffer.alloc(30 + nameBuf.length);
  header[0] = 0x50;
  header[1] = 0x4b;
  header[2] = 0x03;
  header[3] = 0x04;
  header.writeUInt16LE(nameBuf.length, 26);
  nameBuf.copy(header, 30);
  return header;
}

const VALID_DOCX_BYTES = buildMinimalZipWithEntry('word/document.xml');
const NON_DOCX_ZIP_BYTES = buildMinimalZipWithEntry('xl/workbook.xml');
const SAMPLE_PDF_BYTES = Buffer.from('%PDF-1.4\n/Type /Page\n%%EOF', 'utf8');

function buildDocxForm(bytes = VALID_DOCX_BYTES, name = 'test.docx') {
  const form = new FormData();
  form.append(
    'file',
    new Blob([bytes], {
      type: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    }),
    name,
  );
  return form;
}

async function startTestServer(options = {}) {
  const server = createProxyServer(options);
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const { port } = server.address();
  return {
    baseUrl: `http://127.0.0.1:${port}`,
    close: () => new Promise((resolve) => server.close(resolve)),
  };
}

test('hasDocxDocumentEntry accepts valid DOCX ZIP and rejects non-DOCX ZIP', () => {
  assert.equal(hasDocxDocumentEntry(VALID_DOCX_BYTES), true);
  assert.equal(hasDocxDocumentEntry(NON_DOCX_ZIP_BYTES), false);
  assert.equal(hasDocxDocumentEntry(Buffer.from('plain text')), false);
});

test('health endpoint works and app key protects conversion routes', async () => {
  const srv = await startTestServer({
    env: {
      PROXY_APP_KEY: 'secret-app-key',
      CONVERTAPI_TOKEN: 'server-token',
    },
    fetchImpl: async () => new Response(SAMPLE_PDF_BYTES, { status: 200 }),
  });

  try {
    const health = await fetch(`${srv.baseUrl}/health`);
    assert.equal(health.status, 200);
    const meta = await health.json();
    assert.equal(meta.status, 'ok');
    assert.equal(meta.dailyLimitPerUser, 3);

    const unauthorized = await fetch(`${srv.baseUrl}/convert/gotenberg`, {
      method: 'POST',
      body: buildDocxForm(),
    });
    assert.equal(unauthorized.status, 401);

    const wrongFile = await fetch(`${srv.baseUrl}/convert/gotenberg`, {
      method: 'POST',
      headers: { 'X-PrivyTools-App-Key': 'secret-app-key' },
      body: buildDocxForm(NON_DOCX_ZIP_BYTES, 'fake.docx'),
    });
    assert.equal(wrongFile.status, 400);
  } finally {
    await srv.close();
  }
});

test('ConvertAPI enforces 3x/day limit per IP even when X-Device-Id is rotated', async () => {
  let upstreamCalls = 0;
  const srv = await startTestServer({
    env: {
      CONVERTAPI_TOKEN: 'server-token',
      CONVERTAPI_DAILY_LIMIT_PER_USER: '3',
      CONVERTAPI_GLOBAL_DAILY_LIMIT: '25',
    },
    fetchImpl: async () => {
      upstreamCalls += 1;
      return new Response(
        JSON.stringify({
          Files: [{ FileData: SAMPLE_PDF_BYTES.toString('base64') }],
        }),
        { status: 200, headers: { 'Content-Type': 'application/json' } },
      );
    },
  });

  try {
    for (let i = 1; i <= 3; i++) {
      const resp = await fetch(`${srv.baseUrl}/convert/convertapi`, {
        method: 'POST',
        headers: {
          'X-Forwarded-For': '203.0.113.10',
          'X-Device-Id': `spoofed-device-${i}`,
        },
        body: buildDocxForm(),
      });
      assert.equal(resp.status, 200);
      assert.equal(resp.headers.get('x-quota-used'), String(i));
      assert.equal(resp.headers.get('x-quota-remaining'), String(3 - i));
    }

    // 4th attempt from SAME IP with a brand new X-Device-Id MUST be blocked!
    const blocked = await fetch(`${srv.baseUrl}/convert/convertapi`, {
      method: 'POST',
      headers: {
        'X-Forwarded-For': '203.0.113.10',
        'X-Device-Id': 'spoofed-device-999',
      },
      body: buildDocxForm(),
    });
    assert.equal(blocked.status, 429);
    assert.equal(blocked.headers.get('x-quota-exhausted'), 'true');
    assert.equal(upstreamCalls, 3);
  } finally {
    await srv.close();
  }
});

test('ConvertAPI in-flight reservation blocks parallel burst race condition and rolls back failures', async () => {
  let failUpstream = false;
  let upstreamCalls = 0;
  const srv = await startTestServer({
    env: {
      CONVERTAPI_TOKEN: 'server-token',
      CONVERTAPI_DAILY_LIMIT_PER_USER: '3',
    },
    fetchImpl: async () => {
      upstreamCalls += 1;
      await new Promise((r) => setTimeout(r, 80));
      if (failUpstream) {
        return new Response(JSON.stringify({ Message: 'upstream error' }), {
          status: 500,
        });
      }
      return new Response(
        JSON.stringify({
          Files: [{ FileData: SAMPLE_PDF_BYTES.toString('base64') }],
        }),
        { status: 200, headers: { 'Content-Type': 'application/json' } },
      );
    },
  });

  try {
    // 1. Failure does not consume quota
    failUpstream = true;
    const failedResp = await fetch(`${srv.baseUrl}/convert/convertapi`, {
      method: 'POST',
      headers: { 'X-Forwarded-For': '198.51.100.5' },
      body: buildDocxForm(),
    });
    assert.equal(failedResp.status, 500);

    // 2. Parallel burst of 5 requests from same IP: only 3 succeed, 2 get 429!
    failUpstream = false;
    upstreamCalls = 0;
    const responses = await Promise.all(
      Array.from({ length: 5 }, () =>
        fetch(`${srv.baseUrl}/convert/convertapi`, {
          method: 'POST',
          headers: { 'X-Forwarded-For': '198.51.100.5' },
          body: buildDocxForm(),
        }),
      ),
    );
    const okCount = responses.filter((r) => r.status === 200).length;
    const blockedCount = responses.filter((r) => r.status === 429).length;
    assert.equal(okCount, 3);
    assert.equal(blockedCount, 2);
    assert.equal(upstreamCalls, 3);
  } finally {
    await srv.close();
  }
});

test('Gotenberg enforces concurrency=1 queue and rejects overflow cleanly', async () => {
  let maxConcurrentSeen = 0;
  let active = 0;

  const srv = await startTestServer({
    env: {
      GOTENBERG_MAX_CONCURRENCY: '1',
      GOTENBERG_MAX_QUEUE: '1',
    },
    fetchImpl: async () => {
      active += 1;
      maxConcurrentSeen = Math.max(maxConcurrentSeen, active);
      await new Promise((r) => setTimeout(r, 80));
      active -= 1;
      return new Response(SAMPLE_PDF_BYTES, { status: 200 });
    },
  });

  try {
    // 3 simultaneous requests with maxConcurrency=1 and maxQueue=1 -> 2 succeed, 1 gets 429
    const responses = await Promise.all(
      Array.from({ length: 3 }, () =>
        fetch(`${srv.baseUrl}/convert/gotenberg`, {
          method: 'POST',
          body: buildDocxForm(),
        }),
      ),
    );
    assert.equal(maxConcurrentSeen, 1);
    assert.equal(responses.filter((r) => r.status === 200).length, 2);
    assert.equal(responses.filter((r) => r.status === 429).length, 1);
  } finally {
    await srv.close();
  }
});
