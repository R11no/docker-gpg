# ---- Stage 1: Prepare scripts ----
FROM alpine:3.23 AS builder

COPY scripts/ /tmp/scripts/
RUN chmod +x /tmp/scripts/*.sh

# ---- Stage 2: Runtime ----
FROM alpine:3.23

RUN apk add --no-cache \
      gnupg \
      bash \
 && addgroup -g 1000 gpguser \
 && adduser -u 1000 -G gpguser -s /bin/bash -D gpguser \
 && mkdir -p /home/gpguser/output \
 && chown gpguser:gpguser /home/gpguser/output

COPY --from=builder --chown=gpguser:gpguser /tmp/scripts/ /usr/local/bin/

USER gpguser
WORKDIR /home/gpguser

ENTRYPOINT ["/usr/local/bin/container_init.sh"]
CMD []
