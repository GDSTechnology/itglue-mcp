# GDS build: public npm registry only (no @wyre-* dependency). See CHANGELOG.GDS.md.
FROM node:26.15.1-alpine AS builder

WORKDIR /app

# Copy package files
COPY package*.json ./

# Install dependencies
RUN npm ci

# Copy source and build
COPY . .
RUN npm run build

# Drop devDependencies before node_modules is copied into the runtime image,
# so build, test and release tooling does not ship in production.
RUN npm prune --omit=dev

FROM node:26.15.1-alpine AS runner
ARG VERSION=dev
ARG COMMIT_SHA=unknown
ARG BUILD_DATE=unknown

# Pull patched busybox (1.38.0-r13+) for CVE-2026-124747, CVE-2026-38753,
# CVE-2026-38755 and CVE-2025-60876; the node:26-alpine base still ships 1.38.0-r9
RUN apk upgrade --no-cache busybox busybox-binsh

LABEL io.modelcontextprotocol.server.name="io.github.GDSTechnology/itglue-mcp" \
      org.opencontainers.image.source="https://github.com/GDSTechnology/itglue-mcp" \
      org.opencontainers.image.title="itglue-mcp" \
      org.opencontainers.image.vendor="GDS Technology, LLC" \
      org.opencontainers.image.licenses="Apache-2.0" \
      org.opencontainers.image.version="${VERSION}" \
      org.opencontainers.image.revision="${COMMIT_SHA}" \
      org.opencontainers.image.created="${BUILD_DATE}"

WORKDIR /app

ENV NODE_ENV=production

# Create non-root user
RUN addgroup --system --gid 1001 nodejs && \
    adduser --system --uid 1001 mcp

# Copy built files and production dependencies
COPY --from=builder /app/dist ./dist
COPY --from=builder /app/node_modules ./node_modules
COPY --from=builder /app/package.json ./
RUN if [ "$VERSION" != "dev" ]; then node -e "const f='package.json',p=require('./'+f);p.version=process.argv[1];require('fs').writeFileSync(f,JSON.stringify(p,null,2)+'\n')" "$VERSION"; fi

USER mcp

# Expose port for HTTP transport
EXPOSE 8080

# Health check against the actual HTTP endpoint
HEALTHCHECK --interval=30s --timeout=10s --start-period=5s --retries=3 \
  CMD wget --no-verbose --tries=1 --spider http://localhost:8080/health || exit 1

# Set environment variables for HTTP transport.
# 0.0.0.0 is the in-container bind; publish the port on loopback on the host.
# GDS fork: with CONDUIT_S2S_SECRET set, X-Gateway-S2S is enforced as upstream.
# Without it the server starts in compatibility mode (one warning, no S2S
# check), like the pre-S2S image GDS runs. AUTH_MODE=env reads ITGLUE_* from
# the environment; AUTH_MODE=gateway reads credentials from request headers
# and never falls back to the process environment.
ENV GDS_VERSION=${VERSION} GDS_COMMIT_SHA=${COMMIT_SHA} GDS_BUILD_DATE=${BUILD_DATE}
ENV MCP_TRANSPORT=http
ENV MCP_HTTP_PORT=8080
ENV MCP_HTTP_HOST=0.0.0.0
ENV AUTH_MODE=env

CMD ["node", "dist/index.js"]
