# Verifier image for blobstore-gc-recovery (never shown to the agent).
# Same multi-arch base as the agent image: python:3.12-slim (3.12.16, trixie).
FROM python:3.12-slim@sha256:5b5fe805d367f8f5a359ded6ab2652b7f9a206453ee6ee789c0045ba6ec15016

RUN pip install --no-cache-dir pytest==8.3.4 pluggy==1.5.0 iniconfig==2.0.0 packaging==24.2 \
 && useradd --system --uid 990 --user-group --no-create-home --shell /usr/sbin/nologin blobd \
 && mkdir -p /var/log/blobd /app \
 && chown blobd:blobd /var/log/blobd

COPY . /tests/
RUN chmod +x /tests/test.sh && rm -rf /tests/tools

WORKDIR /app
CMD ["sleep", "infinity"]
