# syntax=docker/dockerfile:1

FROM --platform=$BUILDPLATFORM docker.io/library/caddy:2.11.9-builder-alpine AS builder

ARG BUILDPLATFORM
ARG TARGETOS
ARG TARGETARCH

# Fetch latest with:
# curl -s https://proxy.golang.org/github.com/caddy-dns/desec/@latest
ARG DESEC_VERSION="v1.1.0"

# Install runtime data files (CA certs for ACME/deSEC, MIME types for file_server)
# and create the directory layout expected by Caddy.
RUN apk add --no-cache --upgrade ca-certificates mailcap && \
    mkdir -p /rootfs/config/caddy /rootfs/data/caddy /rootfs/etc/caddy /rootfs/srv /rootfs/tmp && \
    chmod 1777 /rootfs/tmp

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

FROM scratch

COPY --from=builder /rootfs /
COPY --from=builder /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/ca-certificates.crt
COPY --from=builder /etc/mime.types /etc/mime.types
COPY --from=builder --chmod=0755 /usr/bin/caddy /usr/bin/caddy

ENV PATH=/usr/bin
ENV XDG_CONFIG_HOME=/config
ENV XDG_DATA_HOME=/data

EXPOSE 80
EXPOSE 443
EXPOSE 443/udp
EXPOSE 2019

WORKDIR /srv

CMD ["caddy", "run", "--config", "/etc/caddy/Caddyfile", "--adapter", "caddyfile"]
