# All-in-One PrivyTools Word-to-PDF Container (Gotenberg + LibreOffice + MS-Metric Fonts + Secure Proxy)
# Optimized for 1-container Free Tier hosting (Render / Koyeb / Railway / VPS).

FROM node:20-bookworm-slim AS node-runtime

FROM gotenberg/gotenberg:8

USER root

# Copy standalone Node.js 20 binary (same Debian Bookworm glibc, zero npm bloat)
COPY --from=node-runtime /usr/local/bin/node /usr/local/bin/node

# Install Microsoft Word metric-compatible fonts:
# - Carlito  -> Calibri
# - Caladea  -> Cambria
# - Liberation -> Arial, Times New Roman, Courier New
RUN apt-get update && apt-get install -y --no-install-recommends \
    fonts-crosextra-carlito \
    fonts-crosextra-caladea \
    fonts-liberation \
    fonts-dejavu-core \
    fonts-noto-core \
    && fc-cache -f -v \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/*

WORKDIR /app
COPY proxy/server.mjs /app/server.mjs
COPY entrypoint.sh /app/entrypoint.sh

# Normalize line endings (safe when built from Windows) and set executable permissions
RUN sed -i 's/\r$//' /app/entrypoint.sh \
    && chmod +x /app/entrypoint.sh \
    && chown -R gotenberg:gotenberg /app

USER gotenberg

ENV PORT=8080
ENV GOTENBERG_INTERNAL_URL=http://127.0.0.1:3000
ENV GOTENBERG_MAX_FILE_MB=8
ENV GOTENBERG_MAX_CONCURRENCY=1
ENV CONVERTAPI_DAILY_LIMIT_PER_USER=3
ENV CONVERTAPI_GLOBAL_DAILY_LIMIT=25
ENV CONVERTAPI_MAX_FILE_MB=8
ENV QUOTA_TZ_OFFSET_HOURS=7

EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 \
    CMD node -e "fetch('http://127.0.0.1:' + (process.env.PORT || 8080) + '/health').then(r => process.exit(r.ok ? 0 : 1)).catch(() => process.exit(1))"

ENTRYPOINT ["/app/entrypoint.sh"]
