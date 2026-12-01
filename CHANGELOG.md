# Changelog

All notable user-visible changes to the WebDAV Server TOS application package.

## 1.76.0-2 — 2026-12-01

Remediation of the `1.76.0-1` listing review (aarch64 on hold). The package
raised three items: **P2** (blocking), **F11** and **T1**.

### P2 — help link was a source-browsing page (fixed)

`config.ini.help` pointed at `https://github.com/Moechz/webdav/blob/main/PRIVACY.md`,
which the reviewer classified as a source-code browsing page rather than a
rendered help document. The help URL is now the GitHub Pages site built from
`docs/`:

- **<https://moechz.github.io/webdav/>** — install, sign-in, client setup,
  password rotation, backup, uninstall, privacy, security, troubleshooting.
- The page is public, needs no sign-in, and is not a code-hosting browse view.
- `tools/verify.py` now fails the build when `help` is not an `https://` URL,
  points at a private/loopback address or a `file:`/relative path, or matches
  `github.com/<owner>/<repo>/(blob|tree|raw)/`.

### F11 — data left after uninstall (documented, platform limitation)

TOS Docker packages have **no uninstall hook**, so the data folder cannot be
removed by the package itself. `README.md` and the help page now spell out the
one data directory, the App Center “delete data” option and the exact manual
command (`rm -rf /Volume1/DockerAppData/webdavdocker/`). No other application
data exists.

### T1 — High/Critical CVE (cannot be fixed from the packaging side)

The review attached no CVE number or component name, so the finding was
reconstructed from the pinned image and public vulnerability databases:

| Item | Evidence |
|---|---|
| Runtime release | `rclone v1.76.0`, built 2026-11-06, **the newest upstream release**; GitHub has no `v1.77.x` and the Docker Hub tag list has no newer build. |
| Image | `rclone/rclone:1.76.0@sha256:7cbeec24…e466`; the tags `1.76`, `1.76.0` and `latest` all resolve to that same index digest, so there is no rebuilt image to move to. |
| Base OS | Alpine Linux **3.24.4**; `zlib 1.3.2-r1` is affected by **CVE-2026-4738** (NVD CVSS 4.0 base score **9.4 CRITICAL**). Alpine fixed it in `zlib 1.4-r0`, which is already in the v3.24 package index — the image simply has not been rebuilt. |
| Go stdlib | `rclone` is built with **go1.27.3**; `GO-2026-6859` / `CVE-2026-97054` (MaxBytesReader header race, fixed in go1.27.4) applies to the toolchain, not to this package. |

Why it is not fixed here:

1. There is no newer rclone release or rebuilt rclone image to upgrade to, and
   the image digest is already pinned.
2. Building our own image (`alpine` + static rclone binary) would replace a
   verified upstream image with an unmaintained local rebuild, cannot be
   runtime-tested on aarch64 on this NAS, and would still carry the go1.27.3
   build. That is exactly the unverified runtime we must not introduce for a
   CVE fix.
3. The remaining exposure is therefore an upstream rebuild, not a packaging
   change.

Compensating controls and reachability (verified on the pinned image):

- Alpine's `libz.so.1` does **not** contain the `inflateBack9` symbol named by
  CVE-2026-4738, so the vulnerable module is not compiled into the library.
- `rclone` is a **statically linked Go binary** and does not use the system
  zlib at all; `busybox` links only musl.
- `rclone serve webdav` does not use `http.MaxBytesReader`, the only trigger
  for CVE-2026-97054 in this deployment (only `rclone serve restic`/`dlna`,
  which this package does not start, do).
- The service makes no outbound connections and is meant for a trusted LAN or
  behind a TLS reverse proxy; Basic auth over plain HTTP is the larger risk and
  is documented.

Follow-up plan: re-check rclone releases (and Docker Hub digests for `1.76.x`)
on every review round; when a new upstream image appears, re-pin by index digest
and re-scan. The residual risk remains visible to the next scan until then.

### Packaging / verification

- Version bumped to **1.76.0-2**; host port 8112 and the data folder are
  unchanged.
- Added `test/smoke.sh` (functional WebDAV gate: 401, wrong password, listing,
  PROPFIND, PUT/GET/HEAD, MKCOL, COPY, MOVE, excluded password file, cleanup).
- `tools/verify.py` additionally rejects ASCII semicolons in `lang` values so a
  store-parser truncation cannot come back.

## 1.76.0-1 — 2026-11-25

Remediation of the App Center listing review for `1.0.0-3` (C3, C9, T1),
with the runtime and both architectures rebuilt.

### Security (T1)

- Replaced the former `ugeek/webdav:amd64` image (built 2022-11-24 on Debian
  10.6, which is end-of-life) with **rclone 1.76.0**, the current upstream
  release (2026-11-06). The old image remains vulnerable and is no longer used.
- Verified that `ugeek/docker-webdav` has had **no commit since 2022-11-20, no
  tags and no releases**, so there is no newer ugeek image to upgrade to.
- Pinned `rclone/rclone:1.76.0` by tag and by the multi-architecture OCI index
  digest `sha256:7cbeec24…e466`. The same digest contains `linux/amd64` and
  `linux/arm64`, so the aarch64 package is genuine rather than a relabelled
  x86_64 or arm32 image.
- The new image is based on current Alpine Linux 3.24 and runs as uid 1000.

### Compliance (C3 / C4 / C5 / C7 / C8)

- Added `PRIVACY.md`: what is stored (files, metadata, password, access logs),
  where it is stored, retention, user rights and deletion channels, security
  measures and the third-party endpoint table.
- `config.ini` `help` now points to
  `https://github.com/Moechz/webdav/blob/main/PRIVACY.md`, a public URL.
- Documented explicitly that the service **does not contact any third party at
  runtime**. The only external request is the anonymous Docker Hub image pull at
  install/upgrade. Files, names and passwords never leave the NAS.
- Documented the access-log contents (client IP, time, method, path, status) and
  that DockerEngine, not the app, retains them.

### Description (C9)

- Rewrote the English, `zh-cn` and `zh-hk` descriptions, plus all fallback
  languages, to match the delivered service:
  - one WebDAV folder, single account `tos`, random password in the data folder;
  - read/write with `PROPFIND`, `PUT`, `GET`, `MKCOL`, `COPY`, `MOVE`, `DELETE`;
  - plain HTTP only, **no built-in TLS**;
  - no web admin UI, no multi-user accounts.
- Removed the old `beaverhabits` habit-tracker text and the incorrect claims
  ("per-app credentials", "rebuilds nginx", "only x86_64 because upstream only
  publishes amd64").
- Removed all ASCII semicolons from `webdavdocker.lang` so the store parser does
  not truncate any value.

### Packaging

- Entrypoint now starts `rclone serve webdav` as PID 1 after generating or
  reusing `/media/.webdav-password` (mode `0600`).
- The password file is excluded from WebDAV responses and is not passed on the
  command line.
- Healthcheck asserts that the server answers with `401 Unauthorized`, which also
  proves authentication is enforced.
- Added `security_opt: no-new-privileges:true`.
- Added the **aarch64** package. Port remains **8112** (host) → 8080 (container).
- Removed the contaminated `probe` block (it described `daya0576/beaverhabits`)
  and the dangling `entrypoint_file` path from `tosapp.json`.
- README now covers repository layout, privacy, notices, build, data/uninstall
  and limitations.

### Compatibility

- Existing data in `/Volume1/DockerAppData/webdavdocker/media` is preserved.
- The existing `.webdav-password` is reused, so configured clients keep working.
- The host port is unchanged at 8112.

## 1.0.0-1 — 2026-11-12

### Added
- First release. WebDAV Server (`ugeek/webdav:amd64`, Docker Hub official image,
  unmodified) packaged as a TOS 7 Docker application, published on port 8112 and
  running as a non-root user (1000:1000).
- Persistent data is kept under `/Volume1/DockerAppData/webdavdocker/`.
