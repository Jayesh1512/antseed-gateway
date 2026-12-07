# Antseed API-key gateway (buyer + gateway) in one image.
# Runs unprivileged, keeps all state in /var/lib/antseed, serves the gateway
# and the console on $ANTSEED_GATEWAY_PORT.
FROM node:24-bookworm-slim

# Pinned CLI version: the systemd installer pins too, and an unpinned tag would
# silently change behaviour on every rebuild.
ARG ANTSEED_CLI_VERSION=0.1.274

RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl tini \
 && rm -rf /var/lib/apt/lists/*

RUN npm install -g --no-fund --no-audit "@antseed/cli@${ANTSEED_CLI_VERSION}" \
 && antseed --version

RUN groupadd -g 10001 antseed \
 && useradd -u 10001 -g antseed -d /var/lib/antseed -s /usr/sbin/nologin antseed \
 && mkdir -p /var/lib/antseed \
 && chown -R antseed:antseed /var/lib/antseed

ENV HOME=/var/lib/antseed \
    ANTSEED_SUPERVISED=1 \
    ANTSEED_BUYER_PORT=8377 \
    ANTSEED_GATEWAY_HOST=0.0.0.0 \
    ANTSEED_GATEWAY_PORT=8379

COPY entrypoint.sh /usr/local/bin/antseed-entrypoint.sh
RUN chmod 0755 /usr/local/bin/antseed-entrypoint.sh

USER antseed
WORKDIR /var/lib/antseed

VOLUME ["/var/lib/antseed"]
EXPOSE 8377 8379

ENTRYPOINT ["/usr/bin/tini", "--"]
CMD ["/usr/local/bin/antseed-entrypoint.sh"]
