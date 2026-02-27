FROM python:3.11-slim

RUN apt-get update && \
    apt-get install -y --no-install-recommends curl jq && \
    pip install --no-cache-dir websockets && \
    rm -rf /var/lib/apt/lists/*

COPY setup-pi.sh /setup-pi.sh
RUN chmod +x /setup-pi.sh

ENTRYPOINT ["/setup-pi.sh"]
