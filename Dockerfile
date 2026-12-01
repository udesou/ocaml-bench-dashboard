# Serve the pre-built static dashboard.
#
# The site is fully static: `npm run build` bakes the ingested run into
# `dist/` (see README "Share the dashboard"), so this image just serves those
# files with nginx — no OCaml, Node, or ingestor at run time. Build `dist/`
# FIRST, then build this image.
#
#   export BENCH_RUN_DIR=~/running-ng/<a-run>
#   npm run build
#   docker build --build-arg RUN_LABEL=<run> -t ocaml-bench-dashboard:<run> .
#   docker run --rm -p 8080:80 ocaml-bench-dashboard:<run>   # http://localhost:8080
# Pin a patched nginx (>= 1.31.9 fixes CVE-2026-123007). A floating tag like
# `nginx:alpine` silently reuses whatever stale copy the build host has cached.
# Bump this when nginx publishes a security fix (https://nginx.org/en/security_advisories.html).
FROM nginx:1.31.9-alpine

# Provenance: which benchmark run is baked into this image (shown by
# `docker inspect`). Defaults to unknown when not passed.
ARG RUN_LABEL=unknown
LABEL org.opencontainers.image.title="OCaml Benchmark Dashboard" \
      org.opencontainers.image.description="Static OCaml benchmark dashboard; baked run: ${RUN_LABEL}" \
      org.opencontainers.image.source="https://github.com/udesou/ocaml-bench-dashboard"

# Clean-URL routing (/curves -> curves.html); see nginx.conf.
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY dist/ /usr/share/nginx/html/
