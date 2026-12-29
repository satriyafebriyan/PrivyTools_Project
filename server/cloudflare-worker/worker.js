// Cloudflare Worker: PrivyTools Secure ConvertAPI Proxy (Free Tier, No Card)
// Protects CONVERTAPI_TOKEN on the server and enforces 3x/day per IP & Device ID
// + global daily cap persisted in Cloudflare Workers KV.

const DEFAULT_DAILY_LIMIT = 3;
const DEFAULT_GLOBAL_LIMIT = 25;
const DEFAULT_MAX_FILE_MB = 8;
const DEFAULT_TZ_OFFSET_HOURS = 7; // WIB (UTC+7)

function corsHeaders(env) {
  return {
    'Access-Control-Allow-Origin': env.CORS_ORIGIN || '*',
    'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
    'Access-Control-Allow-Headers':
      'Content-Type, X-PrivyTools-App-Key, X-Device-Id',
    'Access-Control-Expose-Headers':
      'X-Quota-Used, X-Quota-Remaining, X-Quota-Limit, X-Quota-Exhausted',
  };
}

function jsonResponse(env, status, payload, extraHeaders = {}) {
  return new Response(JSON.stringify(payload), {
    status,
    headers: {
      'Content-Type': 'application/json; charset=utf-8',
      'Cache-Control': 'no-store',
      ...corsHeaders(env),
      ...extraHeaders,
    },
  });
}

function parsePositiveInt(raw, fallback) {
  const n = Number(raw);
  return Number.isFinite(n) && n >= 1 ? Math.floor(n) : fallback;
}

function getQuotaDateKey(tzOffsetHours) {
  const shifted = new Date(Date.now() + tzOffsetHours * 3600 * 1000);
  const y = shifted.getUTCFullYear();
  const m = String(shifted.getUTCMonth() + 1).padStart(2, '0');
  const d = String(shifted.getUTCDate()).padStart(2, '0');
  return `${y}-${m}-${d}`;
}

async function sha256Hex(text) {
  const data = new TextEncoder().encode(text);
  const hash = await crypto.subtle.digest('SHA-256', data);
  return Array.from(new Uint8Array(hash))
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
}

function timingSafeEqualStr(a, b) {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) {
    diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return diff === 0;
}

function hasDocxDocumentEntry(bytes) {
  if (
    bytes.length < 30 ||
    bytes[0] !== 0x50 ||
    bytes[1] !== 0x4b ||
    bytes[2] !== 0x03 ||
    bytes[3] !== 0x04
  ) {
    return false;
  }
  const latin1 = new TextDecoder('latin1').decode(bytes).toLowerCase();
  const target = 'word/document.xml';
  let idx = latin1.indexOf(target);
  while (idx !== -1) {
    const localPos = idx - 30;
    const centralPos = idx - 46;
    const isLocal =
      localPos >= 0 &&
      bytes[localPos] === 0x50 &&
      bytes[localPos + 1] === 0x4b &&
      bytes[localPos + 2] === 0x03 &&
      bytes[localPos + 3] === 0x04;
    const isCentral =
      centralPos >= 0 &&
      bytes[centralPos] === 0x50 &&
      bytes[centralPos + 1] === 0x4b &&
      bytes[centralPos + 2] === 0x01 &&
      bytes[centralPos + 3] === 0x02;
    if (isLocal || isCentral) return true;
    idx = latin1.indexOf(target, idx + 1);
  }
  return false;
}

function base64ToUint8Array(base64) {
  const binary = atob(base64);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes;
}

function isPdfHeader(bytes) {
  return (
    bytes.length >= 5 &&
    bytes[0] === 0x25 &&
    bytes[1] === 0x50 &&
    bytes[2] === 0x44 &&
    bytes[3] === 0x46 &&
    bytes[4] === 0x2d
  );
}

export default {
  async fetch(request, env) {
    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: corsHeaders(env) });
    }

    const url = new URL(request.url);
    const kv = env.QUOTA_KV || env.KV;
    const dailyLimit = parsePositiveInt(
      env.DAILY_LIMIT_PER_USER,
      DEFAULT_DAILY_LIMIT,
    );
    const globalLimit = Math.max(
      dailyLimit,
      parsePositiveInt(env.GLOBAL_DAILY_LIMIT, DEFAULT_GLOBAL_LIMIT),
    );
    const maxBytes =
      parsePositiveInt(env.CONVERTAPI_MAX_FILE_MB, DEFAULT_MAX_FILE_MB) *
      1024 *
      1024;
    const tzOffset = Number.isFinite(Number(env.QUOTA_TZ_OFFSET_HOURS))
      ? Number(env.QUOTA_TZ_OFFSET_HOURS)
      : DEFAULT_TZ_OFFSET_HOURS;
    const today = getQuotaDateKey(tzOffset);

    if (request.method === 'GET' && url.pathname === '/health') {
      return jsonResponse(env, 200, {
        status: 'ok',
        runtime: 'cloudflare-workers',
        convertApiConfigured: Boolean((env.CONVERTAPI_TOKEN || '').trim()),
        kvBound: Boolean(kv),
        dailyLimitPerUser: dailyLimit,
        quotaDate: today,
      });
    }

    const expectedKey = (env.PROXY_APP_KEY || '').trim();
    if (expectedKey) {
      const providedKey = (
        request.headers.get('X-PrivyTools-App-Key') || ''
      ).trim();
      if (!providedKey || !timingSafeEqualStr(providedKey, expectedKey)) {
        return jsonResponse(env, 401, { error: 'App key tidak valid.' });
      }
    }

    if (request.method === 'POST' && url.pathname === '/convert/gotenberg') {
      return jsonResponse(env, 501, {
        error:
          'Mode Standar HD (Gotenberg) membutuhkan server Docker. Gunakan Ultra HD (ConvertAPI) atau Mode Lokal.',
      });
    }

    if (request.method !== 'POST' || url.pathname !== '/convert/convertapi') {
      return jsonResponse(env, 404, { error: 'Endpoint tidak ditemukan.' });
    }

    const token = (env.CONVERTAPI_TOKEN || '').trim();
    if (!token) {
      return jsonResponse(env, 503, {
        error: 'CONVERTAPI_TOKEN belum diset di Cloudflare Secrets.',
      });
    }

    const rawIp =
      request.headers.get('CF-Connecting-IP') ||
      (request.headers.get('X-Forwarded-For') || '').split(',')[0].trim() ||
      'unknown';
    const rawDevice = (request.headers.get('X-Device-Id') || '').trim();
    const ipHash = await sha256Hex(`ip:${rawIp}`);
    const devHash = rawDevice ? await sha256Hex(`dev:${rawDevice}`) : '';

    const globalKey = `pt:q:${today}:global`;
    const ipKey = `pt:q:${today}:ip:${ipHash}`;
    const devKey = devHash ? `pt:q:${today}:dev:${devHash}` : '';

    let globalUsed = 0;
    let ipUsed = 0;
    let devUsed = 0;

    if (kv) {
      const [gRaw, iRaw, dRaw] = await Promise.all([
        kv.get(globalKey),
        kv.get(ipKey),
        devKey ? kv.get(devKey) : Promise.resolve(null),
      ]);
      globalUsed = Number(gRaw || 0);
      ipUsed = Number(iRaw || 0);
      devUsed = Number(dRaw || 0);
    }

    const userUsed = Math.max(ipUsed, devUsed);
    if (userUsed >= dailyLimit) {
      return jsonResponse(
        env,
        429,
        {
          error: `Batas harian ConvertAPI (${dailyLimit}x/hari) telah tercapai. Gunakan Mode Lokal atau API pribadi di Pengaturan.`,
        },
        {
          'X-Quota-Used': String(userUsed),
          'X-Quota-Remaining': '0',
          'X-Quota-Limit': String(dailyLimit),
          'X-Quota-Exhausted': 'true',
        },
      );
    }

    if (globalUsed >= globalLimit) {
      return jsonResponse(
        env,
        429,
        {
          error:
            'Kuota harian global ConvertAPI hari ini sudah penuh. Gunakan Mode Lokal atau API pribadi di Pengaturan.',
        },
        {
          'X-Quota-Used': String(userUsed),
          'X-Quota-Remaining': '0',
          'X-Quota-Limit': String(dailyLimit),
          'X-Quota-Exhausted': 'true',
        },
      );
    }

    const contentType = request.headers.get('Content-Type') || '';
    if (!contentType.toLowerCase().includes('multipart/form-data')) {
      return jsonResponse(env, 400, {
        error: 'Content-Type harus multipart/form-data.',
      });
    }

    const declaredLen = Number(request.headers.get('Content-Length') || 0);
    if (Number.isFinite(declaredLen) && declaredLen > maxBytes + 256 * 1024) {
      return jsonResponse(env, 413, {
        error: 'Ukuran file melebihi batas maksimal 8 MB.',
      });
    }

    let formData;
    try {
      formData = await request.formData();
    } catch {
      return jsonResponse(env, 400, { error: 'Payload multipart tidak valid.' });
    }

    const uploaded =
      formData.get('file') || formData.get('files') || formData.get('File');
    if (!uploaded || typeof uploaded === 'string') {
      return jsonResponse(env, 400, {
        error: 'Field file DOCX tidak ditemukan.',
      });
    }

    const fileBytes = new Uint8Array(await uploaded.arrayBuffer());
    if (fileBytes.length === 0) {
      return jsonResponse(env, 400, { error: 'File DOCX kosong.' });
    }
    if (fileBytes.length > maxBytes) {
      return jsonResponse(env, 413, {
        error: 'Ukuran file melebihi batas maksimal 8 MB.',
      });
    }
    if (!hasDocxDocumentEntry(fileBytes)) {
      return jsonResponse(env, 400, {
        error:
          'File bukan dokumen Word (.docx) yang valid (word/document.xml tidak ditemukan).',
      });
    }

    let safeName = String(uploaded.name || 'document.docx').replace(
      /[^a-zA-Z0-9._-]/g,
      '_',
    );
    if (!safeName.toLowerCase().endsWith('.docx')) {
      safeName = `${safeName}.docx`;
    }

    const outForm = new FormData();
    outForm.append('StoreFile', 'false');
    outForm.append(
      'File',
      new Blob([fileBytes], {
        type: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      }),
      safeName,
    );

    let upstream;
    try {
      upstream = await fetch('https://v2.convertapi.com/convert/docx/to/pdf', {
        method: 'POST',
        headers: { Authorization: `Bearer ${token}` },
        body: outForm,
        signal: AbortSignal.timeout(60_000),
      });
    } catch {
      return jsonResponse(env, 504, {
        error: 'Koneksi ke ConvertAPI timeout.',
      });
    }

    const upstreamText = await upstream.text();
    if (!upstream.ok) {
      let msg = 'ConvertAPI menolak permintaan.';
      try {
        const parsed = JSON.parse(upstreamText);
        if (parsed?.Message) msg = String(parsed.Message);
      } catch {
        // ignore
      }
      return jsonResponse(env, upstream.status, { error: msg });
    }

    let parsed;
    try {
      parsed = JSON.parse(upstreamText);
    } catch {
      return jsonResponse(env, 502, {
        error: 'Respons ConvertAPI tidak valid.',
      });
    }

    const fileData = parsed?.Files?.[0]?.FileData;
    if (typeof fileData !== 'string' || !fileData) {
      return jsonResponse(env, 502, {
        error: 'ConvertAPI tidak mengembalikan data PDF.',
      });
    }

    const pdfBytes = base64ToUint8Array(fileData);
    if (!isPdfHeader(pdfBytes)) {
      return jsonResponse(env, 502, {
        error: 'Data PDF ConvertAPI tidak valid.',
      });
    }

    const nextGlobal = globalUsed + 1;
    const nextIp = ipUsed + 1;
    const nextDev = devUsed + 1;
    const nextUserUsed = Math.max(nextIp, devKey ? nextDev : 0);

    if (kv) {
      const ttl = { expirationTtl: 48 * 3600 };
      const writes = [
        kv.put(globalKey, String(nextGlobal), ttl),
        kv.put(ipKey, String(nextIp), ttl),
      ];
      if (devKey) writes.push(kv.put(devKey, String(nextDev), ttl));
      await Promise.all(writes);
    }

    return new Response(pdfBytes, {
      status: 200,
      headers: {
        'Content-Type': 'application/pdf',
        'Cache-Control': 'no-store',
        'X-Quota-Used': String(nextUserUsed),
        'X-Quota-Remaining': String(Math.max(0, dailyLimit - nextUserUsed)),
        'X-Quota-Limit': String(dailyLimit),
        ...corsHeaders(env),
      },
    });
  },
};
