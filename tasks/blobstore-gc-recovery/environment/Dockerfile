# Agent environment for blobstore-gc-recovery.
# Contains only the broken daemon, its docs and the damaged incident state.
# tests/ and solution/ are never copied into this image.
FROM python:3.12-slim@sha256:5b5fe805d367f8f5a359ded6ab2652b7f9a206453ee6ee789c0045ba6ec15016

# Convenience tools for the on-call engineer (not needed for grading).
RUN apt-get update \
 && apt-get install -y --no-install-recommends curl procps \
 && rm -rf /var/lib/apt/lists/*

COPY app/ /app/
# Production state after the incident: /var/lib/blobd, /etc/blobd, /var/log/blobd,
# /srv/ci-cache (deterministic fixture, mtimes preserved).
ADD fixtures/incident.tar.gz /

WORKDIR /app
CMD ["sleep", "infinity"]
