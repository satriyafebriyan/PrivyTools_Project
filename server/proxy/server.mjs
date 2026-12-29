import http from 'node:http';
import crypto from 'node:crypto';
import fs from 'node:fs/promises';
import { pathToFileURL } from 'node:url';

function parsePositiveInt(raw, fallback) {
  const n = Number(raw);
  return Number.isFinite(n) && n >= 1 ? Math.floor(n) : fallback;
}

function getQuotaDateKey(tzOffsetHours, nowMs = Date.now()) {
  const shifted = new Date(nowMs + tzOffsetHours * 3600 * 1000);
  const y = shifted.getUTCFullYear();
  const m = String(shifted.getUTCMonth() + 1).padStart(2, '0');
  const d = String(shifted.getUTCDate()).padStart(2, '0');
  return `${y}-${m}-${d}`;
}

function sha256(value) {
  return crypto.createHash('sha256').update(value).digest('hex');
}

/**
 * Checks whether a ZIP buffer contains a `word/document.xml` entry header
 * (case-insensitive) to reject renamed non-DOCX ZIP files (.xlsx, .apk, .zip).
 */
export function hasDocxDocumentEntry(buffer) {
  if (
    !Buffer.isBuffer(buffer) ||
    buffer.length < 30 ||
    buffer[0] !== 0x50 ||
    buffer[1] !== 0x4b ||
    buffer[2] !== 0x03 ||
    buffer[3] !== 0x04
  ) {
    return false;
  }

  // Scan ZIP central directory headers (PK\x01\x02) or local file headers (PK\x03\x04)
  // for entry name `word/document.xml`.
  const target = 'word/document.xml';
  const ascii = buffer.toString('latin1').toLowerCase();
  let idx = ascii.indexOf(target);
  while (idx !== -1) {
    // Verify it is part of a ZIP local header (30 bytes before name) or central dir (46 bytes before name)
    const localSigPos = idx - 30;
    const centralSigPos = idx - 46;
    const isLocalHeader =
      localSigPos >= 0 &&
      buffer[localSigPos] === 0x50 &&
      buffer[localSigPos + 1] === 0x4b &&
      buffer[localSigPos + 2] === 0x03 &&
      buffer[localSigPos + 3] === 0x04;
    const isCentralHeader =
      centralSigPos >= 0 &&
      buffer[centralSigPos] === 0x50 &&
      buffer[centralSigPos + 1] === 0x4b &&
      buffer[centralSigPos + 2] === 0x01 &&
      buffer[centralSigPos + 3] === 0x02;
    if (isLocalHeader || isCentralHeader) {
      return true;
    }
    idx = ascii.indexOf(target, idx + 1);
  }
  return false;
}

/**
 * Simple FIFO concurrency limiter for Gotenberg to prevent OOM on 512 MB RAM plans.
 */
class ConcurrencyQueue {
  constructor(maxConcurrent, maxWaiting) {
    this.maxConcurrent = maxConcurrent;
    this.maxWaiting = maxWaiting;
    this.active = 0;
    /** @type {Array<{resolve: Function, reject: Function}>} */
    this.waiters = [];
  }

  acquire(signal) {
    if (this.active < this.maxConcurrent) {
      this.active += 1;
      return Promise.resolve(() => this._release());
    }
    if (this.waiters.length >= this.maxWaiting) {
      const err = new Error(
        'Server konversi sedang sibuk memproses dokumen lain. Coba lagi dalam beberapa detik.',
      );
      err.statusCode = 429;
      return Promise.reject(err);
    }

    return new Promise((resolve, reject) => {
      const waiter = { resolve, reject };
      const onAbort = () => {
        const i = this.waiters.indexOf(waiter);
        if (i !== -1) this.waiters.splice(i, 1);
        const err = new Error('Konversi dibatalkan oleh klien.');
        err.statusCode = 499;
        reject(err);
      };
      if (signal) {
        if (signal.aborted) return onAbort();
        signal.addEventListener('abort', onAbort, { once: true });
      }
      waiter.cleanup = () => {
        if (signal) signal.removeEventListener('abort', onAbort);
      };
      this.waiters.push(waiter);
    });
  }

  _release() {
    this.active = Math.max(0, this.active - 1);
    if (this.waiters.length > 0 && this.active < this.maxConcurrent) {
      const next = this.waiters.shift();
      next.cleanup?.();
      this.active += 1;
      next.resolve(() => this._release());
    }
  }
}

/**
 * Daily quota store supporting:
 * - Separate IP & Device-ID tracking (prevents X-Device-Id rotation bypass)
 * - In-flight reservations (prevents parallel burst race conditions)
 * - Optional Upstash Redis REST or JSON file persistence across restarts/sleep
 */
class DailyQuotaStore {
  constructor({
    tzOffsetHours,
    upstashUrl = '',
    upstashToken = '',
    quotaFilePath = '',
    clock = () => Date.now(),
    fetchImpl = fetch,
  }) {
    this.tzOffsetHours = tzOffsetHours;
    this.upstashUrl = upstashUrl.replace(/\/+$/, '');
    this.upstashToken = upstashToken.trim();
    this.quotaFilePath = quotaFilePath.trim();
    this.clock = clock;
    this.fetchImpl = fetchImpl;

    this.dateKey = getQuotaDateKey(tzOffsetHours, clock());
    this.ipCounts = new Map();
    this.deviceCounts = new Map();
    this.globalCount = 0;

    // In-flight reservations (always in memory per active process)
    this.inFlightIp = new Map();
    this.inFlightDevice = new Map();
    this.inFlightGlobal = 0;
    this._loadedFile = false;
  }

  get hasUpstash() {
    return Boolean(this.upstashUrl && this.upstashToken);
  }

  _resetIfNewDay() {
    const today = getQuotaDateKey(this.tzOffsetHours, this.clock());
    if (today !== this.dateKey) {
      this.dateKey = today;
      this.ipCounts.clear();
      this.deviceCounts.clear();
      this.globalCount = 0;
      this.inFlightIp.clear();
      this.inFlightDevice.clear();
      this.inFlightGlobal = 0;
    }
    return today;
  }

  async _ensureLoadedFromFile() {
    if (this._loadedFile || !this.quotaFilePath || this.hasUpstash) return;
    this._loadedFile = true;
    try {
      const raw = await fs.readFile(this.quotaFilePath, 'utf8');
      const parsed = JSON.parse(raw);
      if (parsed && parsed.dateKey === this.dateKey) {
        this.ipCounts = new Map(Object.entries(parsed.ipCounts || {}));
        this.deviceCounts = new Map(Object.entries(parsed.deviceCounts || {}));
        this.globalCount = Number(parsed.globalCount || 0);
      }
    } catch {
      // File not created yet or unreadable; start cleanly.
    }
  }

  async _persistToFile() {
    if (!this.quotaFilePath || this.hasUpstash) return;
    try {
      const payload = JSON.stringify({
        dateKey: this.dateKey,
        ipCounts: Object.fromEntries(this.ipCounts),
        deviceCounts: Object.fromEntries(this.deviceCounts),
        globalCount: this.globalCount,
      });
      await fs.writeFile(this.quotaFilePath, payload, 'utf8');
    } catch {
      // Best-effort persistence.
    }
  }

  async _upstashPipeline(commands) {
    const resp = await this.fetchImpl(`${this.upstashUrl}/pipeline`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${this.upstashToken}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify(commands),
      signal: AbortSignal.timeout(5_000),
    });
    if (!resp.ok) throw new Error(`Upstash HTTP ${resp.status}`);
    return resp.json();
  }

  async getCounts(ipKey, deviceKey) {
    const today = this._resetIfNewDay();
    if (this.hasUpstash) {
      try {
        const cmds = [
          ['GET', `pt:q:${today}:global`],
          ['GET', `pt:q:${today}:ip:${ipKey}`],
        ];
        if (deviceKey) cmds.push(['GET', `pt:q:${today}:dev:${deviceKey}`]);
        const results = await this._upstashPipeline(cmds);
        const globalUsed = Number(results?.[0]?.result || 0);
        const ipUsed = Number(results?.[1]?.result || 0);
        const devUsed = deviceKey ? Number(results?.[2]?.result || 0) : 0;
        return {
          dateKey: today,
          globalUsed: globalUsed + this.inFlightGlobal,
          ipUsed: ipUsed + (this.inFlightIp.get(ipKey) || 0),
          deviceUsed: deviceKey
            ? devUsed + (this.inFlightDevice.get(deviceKey) || 0)
            : 0,
        };
      } catch {
        // Fall back to in-memory counts if Redis temporarily unreachable.
      }
    }

    await this._ensureLoadedFromFile();
    return {
      dateKey: today,
      globalUsed: this.globalCount + this.inFlightGlobal,
      ipUsed: (this.ipCounts.get(ipKey) || 0) + (this.inFlightIp.get(ipKey) || 0),
      deviceUsed: deviceKey
        ? (this.deviceCounts.get(deviceKey) || 0) +
          (this.inFlightDevice.get(deviceKey) || 0)
        : 0,
    };
  }

  async reserve(ipKey, deviceKey, dailyLimitPerUser, globalDailyLimit) {
    const counts = await this.getCounts(ipKey, deviceKey);
    const effectiveUserUsed = Math.max(counts.ipUsed, counts.deviceUsed);

    if (effectiveUserUsed >= dailyLimitPerUser) {
      return {
        allowed: false,
        reason: 'user',
        used: effectiveUserUsed,
      };
    }
    if (counts.globalUsed >= globalDailyLimit) {
      return {
        allowed: false,
        reason: 'global',
        used: effectiveUserUsed,
      };
    }

    // Reserve in-flight slot immediately (synchronously blocks concurrent bursts)
    this.inFlightGlobal += 1;
    this.inFlightIp.set(ipKey, (this.inFlightIp.get(ipKey) || 0) + 1);
    if (deviceKey) {
      this.inFlightDevice.set(
        deviceKey,
        (this.inFlightDevice.get(deviceKey) || 0) + 1,
      );
    }

    let settled = false;
    return {
      allowed: true,
      commit: async () => {
        if (settled) return effectiveUserUsed + 1;
        settled = true;
        this._releaseInFlight(ipKey, deviceKey);
        const today = this._resetIfNewDay();

        this.globalCount += 1;
        const nextIp = (this.ipCounts.get(ipKey) || 0) + 1;
        this.ipCounts.set(ipKey, nextIp);
        let nextDev = 0;
        if (deviceKey) {
          nextDev = (this.deviceCounts.get(deviceKey) || 0) + 1;
          this.deviceCounts.set(deviceKey, nextDev);
        }

        if (this.hasUpstash) {
          try {
            const ttlSeconds = 48 * 3600;
            const cmds = [
              ['INCR', `pt:q:${today}:global`],
              ['EXPIRE', `pt:q:${today}:global`, ttlSeconds],
              ['INCR', `pt:q:${today}:ip:${ipKey}`],
              ['EXPIRE', `pt:q:${today}:ip:${ipKey}`, ttlSeconds],
            ];
            if (deviceKey) {
              cmds.push(['INCR', `pt:q:${today}:dev:${deviceKey}`]);
              cmds.push(['EXPIRE', `pt:q:${today}:dev:${deviceKey}`, ttlSeconds]);
            }
            const res = await this._upstashPipeline(cmds);
            const rIp = Number(res?.[2]?.result || nextIp);
            const rDev = deviceKey ? Number(res?.[4]?.result || nextDev) : 0;
            return Math.max(rIp, rDev);
          } catch {
            // Fall through to local count.
          }
        }

        await this._persistToFile();
        return Math.max(nextIp, nextDev);
      },
      rollback: () => {
        if (settled) return;
        settled = true;
        this._releaseInFlight(ipKey, deviceKey);
      },
    };
  }

  _releaseInFlight(ipKey, deviceKey) {
    this.inFlightGlobal = Math.max(0, this.inFlightGlobal - 1);
    const curIp = (this.inFlightIp.get(ipKey) || 1) - 1;
    if (curIp <= 0) this.inFlightIp.delete(ipKey);
    else this.inFlightIp.set(ipKey, curIp);

    if (deviceKey) {
      const curDev = (this.inFlightDevice.get(deviceKey) || 1) - 1;
      if (curDev <= 0) this.inFlightDevice.delete(deviceKey);
      else this.inFlightDevice.set(deviceKey, curDev);
    }
  }
}

export function createProxyServer(overrides = {}) {
  const env = { ...process.env, ...overrides.env };
  const fetchImpl = overrides.fetchImpl || fetch;
  const clock = overrides.clock || (() => Date.now());

  const GOTENBERG_INTERNAL_URL = (
    env.GOTENBERG_INTERNAL_URL || 'http://127.0.0.1:3000'
  ).replace(/\/+$/, '');
  const CONVERTAPI_TOKEN = (env.CONVERTAPI_TOKEN || '').trim();
  const PROXY_APP_KEY = (env.PROXY_APP_KEY || '').trim();
  const DAILY_LIMIT_PER_USER = parsePositiveInt(
    env.CONVERTAPI_DAILY_LIMIT_PER_USER,
    3,
  );
  const GLOBAL_DAILY_LIMIT = Math.max(
    DAILY_LIMIT_PER_USER,
    parsePositiveInt(env.CONVERTAPI_GLOBAL_DAILY_LIMIT, 25),
  );
  const CONVERTAPI_MAX_BYTES =
    parsePositiveInt(env.CONVERTAPI_MAX_FILE_MB, 8) * 1024 * 1024;
  const GOTENBERG_MAX_BYTES =
    parsePositiveInt(env.GOTENBERG_MAX_FILE_MB, 8) * 1024 * 1024;
  const GOTENBERG_MAX_CONCURRENCY = parsePositiveInt(
    env.GOTENBERG_MAX_CONCURRENCY,
    1,
  );
  const GOTENBERG_MAX_QUEUE = parsePositiveInt(env.GOTENBERG_MAX_QUEUE, 3);
  const GOTENBERG_RATE_PER_MIN = parsePositiveInt(
    env.GOTENBERG_RATE_LIMIT_PER_MIN,
    12,
  );
  const QUOTA_TZ_OFFSET_HOURS = Number.isFinite(Number(env.QUOTA_TZ_OFFSET_HOURS))
    ? Number(env.QUOTA_TZ_OFFSET_HOURS)
    : 7;

  const gotenbergQueue = new ConcurrencyQueue(
    GOTENBERG_MAX_CONCURRENCY,
    GOTENBERG_MAX_QUEUE,
  );
  /** @type {Map<string, number[]>} */
  const gotenbergWindowHits = new Map();

  const quotaStore = new DailyQuotaStore({
    tzOffsetHours: QUOTA_TZ_OFFSET_HOURS,
    upstashUrl: env.UPSTASH_REDIS_REST_URL || '',
    upstashToken: env.UPSTASH_REDIS_REST_TOKEN || '',
    quotaFilePath: env.QUOTA_STORE_FILE || '',
    clock,
    fetchImpl,
  });

  function corsHeaders() {
    return {
      'Access-Control-Allow-Origin': env.CORS_ORIGIN || '*',
      'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
      'Access-Control-Allow-Headers':
        'Content-Type, X-PrivyTools-App-Key, X-Device-Id',
      'Access-Control-Expose-Headers':
        'X-Quota-Used, X-Quota-Remaining, X-Quota-Limit, X-Quota-Exhausted',
    };
  }

  function sendJson(res, status, payload, extraHeaders = {}) {
    if (res.writableEnded) return;
    const body = JSON.stringify(payload);
    res.writeHead(status, {
      'Content-Type': 'application/json; charset=utf-8',
      'Content-Length': Buffer.byteLength(body),
      'Cache-Control': 'no-store',
      ...corsHeaders(),
      ...extraHeaders,
    });
    res.end(body);
  }

  function isAuthorized(req) {
    if (!PROXY_APP_KEY) return true;
    const provided = String(req.headers['x-privytools-app-key'] || '').trim();
    if (!provided || provided.length !== PROXY_APP_KEY.length) return false;
    return crypto.timingSafeEqual(
      Buffer.from(provided),
      Buffer.from(PROXY_APP_KEY),
    );
  }

  function extractClientIdentities(req) {
    const forwardedFor = String(req.headers['x-forwarded-for'] || '')
      .split(',')[0]
      .trim();
    const rawIp = forwardedFor || req.socket.remoteAddress || 'unknown';
    const rawDeviceId = String(req.headers['x-device-id'] || '').trim();
    return {
      ipKey: sha256(`ip:${rawIp}`),
      deviceKey: rawDeviceId ? sha256(`dev:${rawDeviceId}`) : '',
    };
  }

  function checkGotenbergRateLimit(ipKey) {
    const now = clock();
    const windowStart = now - 60_000;
    const hits = (gotenbergWindowHits.get(ipKey) || []).filter(
      (ts) => ts > windowStart,
    );
    if (hits.length >= GOTENBERG_RATE_PER_MIN) {
      gotenbergWindowHits.set(ipKey, hits);
      return false;
    }
    hits.push(now);
    gotenbergWindowHits.set(ipKey, hits);
    return true;
  }

  async function readMultipartDocx(req, maxBytes) {
    const contentType = String(req.headers['content-type'] || '');
    if (!contentType.toLowerCase().includes('multipart/form-data')) {
      throw Object.assign(new Error('Content-Type harus multipart/form-data.'), {
        statusCode: 400,
      });
    }

    const declaredLength = Number(req.headers['content-length'] || 0);
    if (
      Number.isFinite(declaredLength) &&
      declaredLength > maxBytes + 256 * 1024
    ) {
      throw Object.assign(new Error('Ukuran file melebihi batas maksimal.'), {
        statusCode: 413,
      });
    }

    const chunks = [];
    let total = 0;
    for await (const chunk of req) {
      total += chunk.length;
      if (total > maxBytes + 256 * 1024) {
        throw Object.assign(new Error('Ukuran file melebihi batas maksimal.'), {
          statusCode: 413,
        });
      }
      chunks.push(chunk);
    }

    const rawBody = Buffer.concat(chunks);
    const request = new Request('http://localhost/upload', {
      method: 'POST',
      headers: { 'content-type': contentType },
      body: rawBody,
    });

    const formData = await request.formData();
    const uploaded =
      formData.get('file') || formData.get('files') || formData.get('File');
    if (!uploaded || typeof uploaded === 'string') {
      throw Object.assign(new Error('Field file DOCX tidak ditemukan.'), {
        statusCode: 400,
      });
    }

    const arrayBuffer = await uploaded.arrayBuffer();
    const fileBuffer = Buffer.from(arrayBuffer);

    if (fileBuffer.length === 0) {
      throw Object.assign(new Error('File DOCX kosong.'), { statusCode: 400 });
    }
    if (fileBuffer.length > maxBytes) {
      throw Object.assign(new Error('Ukuran file melebihi batas maksimal.'), {
        statusCode: 413,
      });
    }
    if (!hasDocxDocumentEntry(fileBuffer)) {
      throw Object.assign(
        new Error(
          'File bukan dokumen Word (.docx) yang valid (word/document.xml tidak ditemukan).',
        ),
        { statusCode: 400 },
      );
    }

    let safeName = String(uploaded.name || 'document.docx').replace(
      /[^a-zA-Z0-9._-]/g,
      '_',
    );
    if (!safeName.toLowerCase().endsWith('.docx')) {
      safeName = `${safeName}.docx`;
    }

    return { fileBuffer, fileName: safeName };
  }

  function createRequestAbortSignal(req, timeoutMs) {
    const controller = new AbortController();
    const timer = setTimeout(() => {
      controller.abort(Object.assign(new Error('Timeout'), { name: 'TimeoutError' }));
    }, timeoutMs);
    const onClose = () => {
      if (!req.complete) {
        controller.abort(new Error('Client disconnected'));
      }
    };
    req.on('close', onClose);
    return {
      signal: controller.signal,
      cleanup: () => {
        clearTimeout(timer);
        req.off('close', onClose);
      },
    };
  }

  async function handleGotenberg(req, res) {
    const { ipKey } = extractClientIdentities(req);
    if (!checkGotenbergRateLimit(ipKey)) {
      return sendJson(res, 429, {
        error:
          'Terlalu banyak permintaan konversi dalam 1 menit. Tunggu sebentar lalu coba lagi.',
      });
    }

    const { fileBuffer, fileName } = await readMultipartDocx(
      req,
      GOTENBERG_MAX_BYTES,
    );

    const { signal, cleanup } = createRequestAbortSignal(req, 70_000);
    let release;
    try {
      release = await gotenbergQueue.acquire(signal);

      const form = new FormData();
      form.append(
        'files',
        new Blob([fileBuffer], {
          type: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        }),
        fileName,
      );

      const upstream = await fetchImpl(
        `${GOTENBERG_INTERNAL_URL}/forms/libreoffice/convert`,
        {
          method: 'POST',
          body: form,
          signal,
        },
      );

      const pdfBuffer = Buffer.from(await upstream.arrayBuffer());
      if (!upstream.ok) {
        return sendJson(res, upstream.status, {
          error: 'Gotenberg gagal mengonversi dokumen.',
        });
      }
      if (pdfBuffer.subarray(0, 5).toString('utf8') !== '%PDF-') {
        return sendJson(res, 502, {
          error: 'Respons Gotenberg tidak berisi PDF valid.',
        });
      }

      if (res.writableEnded) return;
      res.writeHead(200, {
        'Content-Type': 'application/pdf',
        'Content-Length': pdfBuffer.length,
        'Cache-Control': 'no-store',
        ...corsHeaders(),
      });
      res.end(pdfBuffer);
    } finally {
      if (release) release();
      cleanup();
    }
  }

  async function handleConvertApi(req, res) {
    if (!CONVERTAPI_TOKEN) {
      return sendJson(res, 503, {
        error: 'CONVERTAPI_TOKEN belum dikonfigurasi di server proxy.',
      });
    }

    const { ipKey, deviceKey } = extractClientIdentities(req);
    const reservation = await quotaStore.reserve(
      ipKey,
      deviceKey,
      DAILY_LIMIT_PER_USER,
      GLOBAL_DAILY_LIMIT,
    );

    if (!reservation.allowed) {
      const msg =
        reservation.reason === 'global'
          ? 'Kuota harian global ConvertAPI hari ini sudah penuh. Gunakan Gotenberg (tanpa batas) atau API pribadi di Pengaturan.'
          : `Batas harian ConvertAPI (${DAILY_LIMIT_PER_USER}x/hari) telah tercapai. Gunakan Gotenberg atau API pribadi di Pengaturan.`;
      return sendJson(
        res,
        429,
        { error: msg },
        {
          'X-Quota-Used': String(reservation.used),
          'X-Quota-Remaining': '0',
          'X-Quota-Limit': String(DAILY_LIMIT_PER_USER),
          'X-Quota-Exhausted': 'true',
        },
      );
    }

    const { signal, cleanup } = createRequestAbortSignal(req, 60_000);
    try {
      const { fileBuffer, fileName } = await readMultipartDocx(
        req,
        CONVERTAPI_MAX_BYTES,
      );

      const form = new FormData();
      form.append('StoreFile', 'false');
      form.append(
        'File',
        new Blob([fileBuffer], {
          type: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        }),
        fileName,
      );

      const upstream = await fetchImpl(
        'https://v2.convertapi.com/convert/docx/to/pdf',
        {
          method: 'POST',
          headers: {
            Authorization: `Bearer ${CONVERTAPI_TOKEN}`,
          },
          body: form,
          signal,
        },
      );

      const upstreamText = await upstream.text();
      if (!upstream.ok) {
        reservation.rollback();
        let message = 'ConvertAPI menolak permintaan.';
        try {
          const parsed = JSON.parse(upstreamText);
          if (parsed?.Message) message = String(parsed.Message);
        } catch {
          // ignore non-JSON
        }
        return sendJson(res, upstream.status, { error: message });
      }

      let parsed;
      try {
        parsed = JSON.parse(upstreamText);
      } catch {
        reservation.rollback();
        return sendJson(res, 502, { error: 'Respons ConvertAPI tidak valid.' });
      }

      const fileData = parsed?.Files?.[0]?.FileData;
      if (typeof fileData !== 'string' || !fileData) {
        reservation.rollback();
        return sendJson(res, 502, {
          error: 'ConvertAPI tidak mengembalikan data PDF.',
        });
      }

      const pdfBuffer = Buffer.from(fileData, 'base64');
      if (pdfBuffer.subarray(0, 5).toString('utf8') !== '%PDF-') {
        reservation.rollback();
        return sendJson(res, 502, {
          error: 'Data PDF ConvertAPI tidak valid.',
        });
      }

      const nextUsed = await reservation.commit();
      if (res.writableEnded) return;

      res.writeHead(200, {
        'Content-Type': 'application/pdf',
        'Content-Length': pdfBuffer.length,
        'Cache-Control': 'no-store',
        'X-Quota-Used': String(nextUsed),
        'X-Quota-Remaining': String(Math.max(0, DAILY_LIMIT_PER_USER - nextUsed)),
        'X-Quota-Limit': String(DAILY_LIMIT_PER_USER),
        ...corsHeaders(),
      });
      res.end(pdfBuffer);
    } catch (err) {
      reservation.rollback();
      throw err;
    } finally {
      cleanup();
    }
  }

  const server = http.createServer(async (req, res) => {
    try {
      if (req.method === 'OPTIONS') {
        res.writeHead(204, corsHeaders());
        return res.end();
      }

      const url = new URL(
        req.url || '/',
        `http://${req.headers.host || 'localhost'}`,
      );

      if (req.method === 'GET' && url.pathname === '/health') {
        const counts = await quotaStore.getCounts('health', '');
        return sendJson(res, 200, {
          status: 'ok',
          gotenbergConfigured: Boolean(GOTENBERG_INTERNAL_URL),
          convertApiConfigured: Boolean(CONVERTAPI_TOKEN),
          dailyLimitPerUser: DAILY_LIMIT_PER_USER,
          maxFileMbGotenberg: Math.round(GOTENBERG_MAX_BYTES / (1024 * 1024)),
          maxFileMbConvertApi: Math.round(CONVERTAPI_MAX_BYTES / (1024 * 1024)),
          persistentQuota: quotaStore.hasUpstash || Boolean(env.QUOTA_STORE_FILE),
          quotaDate: counts.dateKey,
        });
      }

      if (!isAuthorized(req)) {
        return sendJson(res, 401, { error: 'App key tidak valid.' });
      }

      if (req.method === 'POST' && url.pathname === '/convert/gotenberg') {
        return await handleGotenberg(req, res);
      }

      if (req.method === 'POST' && url.pathname === '/convert/convertapi') {
        return await handleConvertApi(req, res);
      }

      return sendJson(res, 404, { error: 'Endpoint tidak ditemukan.' });
    } catch (err) {
      const isTimeout =
        err?.name === 'TimeoutError' || err?.cause?.name === 'TimeoutError';
      const status = isTimeout ? 504 : Number(err?.statusCode) || 500;
      const message = isTimeout
        ? 'Waktu konversi habis (timeout).'
        : err?.message || 'Terjadi kesalahan internal server.';
      return sendJson(res, status, { error: message });
    }
  });

  // Protect against slowloris / hanging uploads
  server.requestTimeout = 90_000;
  server.headersTimeout = 20_000;
  server.keepAliveTimeout = 10_000;

  return server;
}

const isDirectRun =
  process.argv[1] &&
  import.meta.url === pathToFileURL(process.argv[1]).href;

if (isDirectRun) {
  const PORT = parsePositiveInt(process.env.PORT, 8080);
  const server = createProxyServer();
  server.listen(PORT, '0.0.0.0', () => {
    console.log(`PrivyTools Word-to-PDF Proxy listening on port ${PORT}`);
  });
}
