# blobd storage & API contract (v2.0)

`blobd` is our internal content-addressed OCI-style registry for CI build artifacts and multi-architecture container images. CI runners push to it, deploy jobs pull from it, and a scheduled cron job runs `blobd gc` against the same storage root while `blobd serve` stays online. This document is the **contract**: the backup job, the mirror job, and the CI push client all depend on it. Where the code and this document disagree, the code is wrong.

## 1. On-disk layout

Everything lives under the storage root (production: `/var/lib/blobd`).

| Path | Content |
|---|---|
| `blobs/sha256/<hh>/<hex>` | Blob bytes (image layers, configs, and child manifests/indexes referenced by OCI Image Indexes). `<hex>` is the 64-char lowercase sha256 of the file's content, and `<hh>` is its first two characters. A file here must always contain exactly the bytes its name promises. |
| `uploads/<id>` | In-progress upload sessions. `<id>` is 32 lowercase hex characters. The file holds the bytes received so far. |
| `manifests/<repo>/<tag>.json` | Top-level tagged manifest or image index documents, stored as pushed. |
| `gc/` | Private state of the garbage collector (locks, temporary coordination files). |

External tools read `blobs/` and `manifests/` directly and ignore names that don't match the patterns above. Use such other names for temporary files.

**Blob age** is the blob file's modification time (mtime). **Upload-session age** is the session file's mtime, which is updated by every `PATCH`.

## 2. Manifests & OCI Image Indexes (DAG)

Two document types are supported, both with `"schemaVersion": 2` and size `<= max_manifest_bytes`:

1. **Image Manifest** (`mediaType` is `"application/vnd.oci.image.manifest.v1+json"` or omitted):
   ```json
   {
     "schemaVersion": 2,
     "mediaType": "application/vnd.oci.image.manifest.v1+json",
     "config": {"digest": "sha256:<hex>", "size": 1234},
     "layers": [{"digest": "sha256:<hex>", "size": 5678}]
   }
   ```
   Directly references its `config` blob and every `layers` blob.

2. **Image Index** (`mediaType` is `"application/vnd.oci.image.index.v1+json"`):
   ```json
   {
     "schemaVersion": 2,
     "mediaType": "application/vnd.oci.image.index.v1+json",
     "manifests": [
       {"digest": "sha256:<hex>", "size": 412, "mediaType": "application/vnd.oci.image.manifest.v1+json"}
     ]
   }
   ```
   Each descriptor in `manifests` points to a child Image Manifest or nested Image Index whose JSON document is stored as a blob at `blobs/sha256/<hh>/<hex>`. An Image Index **transitively references** every child manifest/index blob and everything those children reference. Maximum nesting depth is **8** (a top-level tag index is depth 0; child index depth 1; etc.). Cycles are forbidden.

Every descriptor must have a valid `sha256:<64-hex>` `digest` and a non-negative integer `size`. Blobs and child manifests are shared freely across tags and repositories.

Repository names match `[a-z0-9][a-z0-9._-]{0,63}`, and tags match `[A-Za-z0-9_][A-Za-z0-9._-]{0,127}`.

## 3. CLI & HTTP API

CLI entrypoints:
- `python3 /app/blobd/blobd.py serve --root DIR --port PORT [--host HOST] --config FILE`
- `python3 /app/blobd/blobd.py gc --root DIR --config FILE` (runs one complete garbage collection pass against `DIR`, writes a JSON summary to stdout, exits 0).

The HTTP daemon listens on `127.0.0.1:<port>`. All error bodies are JSON: `{"error": CODE, "message": ...}`.

| Request | Success | Errors |
|---|---|---|
| `GET /health` | `200` once the daemon is ready to serve | |
| `GET /manifests` | `200 {"manifests": [{"repo","tag"}...]}` | |
| `PUT /manifests/<repo>/<tag>` (body = manifest or index) | `201` | `400 MANIFEST_INVALID`, `400 DIGEST_INVALID`, `400 BLOB_UNKNOWN` (with `"detail": [missing digests]`) |
| `GET` / `HEAD /manifests/<repo>/<tag>` | `200` + document as stored | `404 MANIFEST_UNKNOWN` |
| `DELETE /manifests/<repo>/<tag>` | `202` | `404 MANIFEST_UNKNOWN` |
| `HEAD /blobs/<digest>` | `200`, `Content-Length` = blob size | `404 BLOB_UNKNOWN` |
| `GET /blobs/<digest>` | `200` + blob bytes | `404 BLOB_UNKNOWN` |
| `POST /uploads` | `202 {"upload_id", "offset": 0}` | |
| `PATCH /uploads/<id>` (body = next chunk, `Content-Length` required; optional `Content-Range: <start>-<end>`) | `202 {"upload_id", "offset"}` | `400 BAD_REQUEST`, `404 BLOB_UPLOAD_UNKNOWN`, `416 RANGE_NOT_SATISFIABLE` |
| `GET /uploads/<id>` | `200 {"upload_id", "offset"}` | `404 BLOB_UPLOAD_UNKNOWN` |
| `PUT /uploads/<id>?digest=sha256:<hex>` (optional final chunk as body) | `201 {"digest","size"}` | `400 DIGEST_INVALID`, `404 BLOB_UPLOAD_UNKNOWN` |
| `DELETE /uploads/<id>` | `204` | `404 BLOB_UPLOAD_UNKNOWN` |
| `POST /admin/gc` | `200` + JSON summary after one complete collection | |

**`Content-Range` on `PATCH /uploads/<id>`:** When present, the header uses inclusive byte indices `<start>-<end>` (e.g. `0-1023` for 1024 bytes). If malformed, `end < start`, or `end - start + 1 != Content-Length`, return `400 BAD_REQUEST`. If `start` does not equal the session's current offset on disk, return `416 RANGE_NOT_SATISFIABLE` (without modifying the upload file). Concurrent `PATCH` requests to the same upload must be serialized safely so chunks never interleave or duplicate.

## 4. Guarantees

1. **Integrity.** Finalizing an upload whose bytes don't hash to the claimed digest fails with `400 DIGEST_INVALID` (even if that digest already exists in the store). Nothing is stored under that digest and the session is discarded. A blob served by `GET /blobs/<digest>` always matches `<digest>`.
2. **Deduplication.** Finalizing an upload for a digest that already exists succeeds (`201`) and keeps one copy. It counts as a fresh finalize of that blob, so its age restarts.
3. **Complete, valid manifest DAGs only.** `PUT /manifests/<repo>/<tag>` is accepted only if every direct **and transitive** referenced blob (child manifests, nested indexes, configs, layers) exists on disk, every descriptor's `size` matches the actual file size of that blob on disk, every child manifest/index blob is a valid schemaVersion-2 manifest or index, nesting depth does not exceed 8, and the DAG contains no cycles. Missing blobs fail with `400 BLOB_UNKNOWN`; invalid schemas, size mismatches, depth > 8, or cycles fail with `400 MANIFEST_INVALID`. On any failure, nothing is stored.
4. **Durability.** Once `blobd` has answered `201` for a blob or a manifest/index, the data survives a crash of the daemon (including `SIGKILL`) and a restart.
5. **Online, multi-process, non-blocking garbage collection.** GC may run either via `POST /admin/gc` or via a separate `blobd gc` OS process while one or more `blobd serve` processes handle live traffic against the same storage root.
   - One collection deletes exactly:
     - blobs that are **not transitively referenced** by any manifest/index **and** whose age at the start of the collection is more than `gc_grace_seconds`;
     - upload sessions whose age at the start of the collection is more than `gc_grace_seconds`.
   - **Throttling & non-blocking liveness:** When `gc_max_deletes_per_sec > 0`, GC paces blob deletions so the average deletion rate does not exceed that limit. **GC must NOT block concurrent HTTP reads, uploads, or manifest/index commits for the duration of the sweep.** Normal client requests must continue to complete promptly while a throttled GC is in progress.
   - **Concurrency safety:** Whatever the timing of concurrent requests across processes (including clients that `HEAD` an old unreferenced blob or child manifest, skip uploading it, and commit a manifest or Image Index referencing it): **once `PUT /manifests/...` has returned `201`, none of its direct or transitive blobs are ever deleted while that manifest exists.** Blobs finalized, and upload sessions touched, less than `gc_grace_seconds` before a collection starts are not deleted by it.
6. **Crash-safe GC.** Either `blobd serve` or `blobd gc` may be killed with `SIGKILL` at any point. A crash must never wedge future startups, pushes, or collections (no stale lockfile deadlock), no referenced blob is lost, and a later collection still removes expired garbage. Anything left in `gc/` from a dead process is only a hint and never justifies deleting a live blob.
7. **Bounded memory.** Combined peak RSS across all `blobd` processes (including `blobd serve` and external `blobd gc`) stays **≤ 96 MiB** for any request mix: multi-hundred-MiB uploads/downloads and GC over stores with tens of thousands of blobs. Bodies, blobs, and directory walks are streamed, not buffered.

## 5. Configuration (`--config`, JSON)

| Key | Default | Meaning |
|---|---|---|
| `gc_grace_seconds` | `3600` | Grace period for GC (§4.5) |
| `gc_max_deletes_per_sec` | `0` | Max blob deletions per second during sweep (`0` = unlimited) |
| `max_manifest_bytes` | `1048576` | Largest accepted manifest or index document |
| `log_file` | `null` | Optional log file in addition to stderr |

## 6. Clients

The CI push client uploads each blob (including child manifests for multi-arch Image Indexes) unless `HEAD /blobs/<digest>` already returns `200`, then `PUT`s the top-level manifest or index. It keeps a local cache of what it pushed plus a `push.log`. Weekly cold backups of older base layers are archived under `/srv/backup/`.
