# syntax=docker/dockerfile:1

FROM --platform=$BUILDPLATFORM docker.io/library/caddy:2.11.9-builder-alpine AS builder

ARG BUILDPLATFORM
ARG TARGETOS
ARG TARGETARCH

# Fetch latest with:
# curl -s https://proxy.golang.org/github.com/caddy-dns/desec/@latest
ARG DESEC_VERSION="v1.1.0"

# XCADDY_SETCAP=0 avoids attaching security.capability xattrs to
# /usr/bin/caddy, which is unnecessary in rootless Podman.
RUN --mount=type=cache,target=/go/pkg/mod \
    --mount=type=cache,target=/root/.cache/go-build \
    CGO_ENABLED=0 \
    GOOS="${TARGETOS}" \
    GOARCH="${TARGETARCH}" \
    XCADDY_SETCAP=0 \
    xcaddy build \
      --output /usr/bin/caddy \
      --with "github.com/caddy-dns/desec${DESEC_VERSION:+@${DESEC_VERSION}}"

# Smoke-test the compiled binary on the native build platform.
RUN if [ "${TARGETOS}/${TARGETARCH}" = "${BUILDPLATFORM}" ] || [ -z "${TARGETARCH}" ]; then \
      /usr/bin/caddy version && \
      /usr/bin/caddy list-modules | grep -Fx 'dns.providers.desec'; \
    fi

FROM docker.io/library/caddy:2.11.9-alpine

COPY --from=builder --chmod=0755 /usr/bin/caddy /usr/bin/caddy
