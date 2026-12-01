# Third-party notices — WebDAV Server for TerraMaster TOS

This package (`webdavdocker`) is an independent community build by **Moechz**.
It is not affiliated with the rclone project, the former ugeek image or
TerraMaster. All trademarks belong to their owners.

## Vulnerability status of the pinned image (review item T1, 2026-12-01)

The `1.76.0-1` review reported a High/Critical CVE but attached no identifier,
so the finding was reconstructed from the pinned image and public databases.
`rclone 1.76.0` is the newest upstream release (2026-11-06); there is no
`v1.77.x` and Docker Hub tags `1.76`, `1.76.0` and `latest` all resolve to the
same multi-architecture index digest `sha256:7cbeec24…e466`, so no newer or
rebuilt rclone image exists to upgrade to.

| Component | Version | Finding | Fix available | Reachable here |
|---|---|---|---|---|
| Alpine Linux base | 3.24.4 | — | — | — |
| `zlib` (Alpine package) | `1.3.2-r1` | **CVE-2026-4738**, CVSS 4.0 base **9.4** (CRITICAL), per NVD and Alpine secdb | Alpine `zlib 1.4-r0` (already in the v3.24 index, but the upstream image has not been rebuilt) | **No**: `libz.so.1` in the image does not contain the `inflateBack9`/`inflateBack9End` symbols named by the CVE, so the vulnerable module is not compiled in |
| `rclone` binary | 1.76.0, static Go build with **go1.27.3** | `GO-2026-6859` / `CVE-2026-97054`, MaxBytesReader header race, fixed in go1.27.4 | Next rclone release (needs upstream toolchain update) | **No**: this package starts `rclone serve webdav`, which does not use `http.MaxBytesReader` (only `rclone serve restic`/`dlna` do) |

Why this package does not build its own image to clear the finding:

- A local `alpine` + static-binary image would replace a verified upstream image
  with an unmaintained rebuild, cannot be runtime-tested on aarch64 here, and
  would still contain the go1.27.3 build. That introduces an unverified runtime,
  which is worse than a documented upstream dependency.
- The image is a static Go binary plus the Alpine base; the system zlib is not
  used by rclone at all. `busybox` links only musl.

Follow-up: re-check <https://github.com/rclone/rclone/releases> and the Docker
Hub digests for `1.76.x` on each review round; when a new image is published,
re-pin it by index digest and rebuild both architectures. Until then the finding
stays visible in the next vulnerability scan and is disclosed here rather than
suppressed.

## Runtime: rclone 1.76.0

- Project: **rclone** — <https://github.com/rclone/rclone>
- Documentation for the WebDAV server command:
  <https://rclone.org/commands/rclone_serve_webdav/>
- License: **MIT** (verified from the upstream repository and the image labels)
- Copyright: Nick Craig-Wood and the rclone contributors
- Container image: `rclone/rclone:1.76.0` from Docker Hub, used **unmodified**
- Pinned digest (multi-architecture OCI index):
  `sha256:7cbeec24a44f206067597c0368be4de90ae19a64d5113c7d1938bd737a81e466`
- Platforms in that index: `linux/amd64`, `linux/arm64`, `linux/arm/v6`,
  `linux/arm/v7`, `linux/386`
- Base operating system of the image: Alpine Linux 3.24 (musl, current stable)
- No rclone source code is redistributed in this repository. The image is pulled
  from Docker Hub at install time, exactly as published upstream.

The package starts the upstream binary with:

```text
rclone serve webdav /media --addr :8080 --log-level INFO
```

The only local additions are the generated password file and the `--exclude`
rule that hides that file from WebDAV clients. See `src/entrypoint.sh`.

## Former runtime (no longer used): ugeek/webdav

Releases up to `1.0.0-3` ran `ugeek/webdav:amd64` from Docker Hub. That image was
built on **2022-11-24** on Debian 10.6 (end-of-life), and the upstream repository
<https://github.com/ugeek/docker-webdav> has had no commit since **2022-11-20**,
no tags and no releases. It is retained here only as history and is **not**
referenced by the current package. Its upstream license is MIT.

## TerraMaster tooling

`TOSAppSelfTestingTool` is an official TerraMaster utility, redistributed in this
repository unmodified for local package validation. It is not part of the
installed application.

## Packaging license

The packaging files in this repository (config.ini, lang file, compose file,
entrypoint wrapper, build scripts and documentation) are released under the
**MIT License** — see `LICENSE`. The rclone image remains under its own MIT
license. Nothing in this repository grants rights to the TerraMaster name,
logos or App Center.
