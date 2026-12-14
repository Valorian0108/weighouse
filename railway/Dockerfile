# weighhouse oracle feeder image.
# Two STATIC linux/amd64 binaries (built locally by build-scripts) are bundled so
# the runtime needs no glibc-matched base and no cloud compile of the gno tree.
# ca-certificates is required: the feeder fetches prices over HTTPS and gnokey
# talks to the chain RPC over HTTPS.
FROM debian:bookworm-slim

RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates \
 && rm -rf /var/lib/apt/lists/*

COPY bin/gnokey /usr/local/bin/gnokey
COPY bin/feeder /usr/local/bin/feeder
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /usr/local/bin/gnokey /usr/local/bin/feeder /entrypoint.sh

ENV HOME=/root \
    GNOHOME=/root/.config/gno \
    PATH=/usr/local/bin:/usr/bin:/bin

# Railway runs the start command from railway.json; CMD is the fallback.
CMD ["/entrypoint.sh"]
