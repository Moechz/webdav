# WebDAV Server for TerraMaster TOS 7

> TerraMaster TOS 7 App Center — **Docker application** package for a
> single-folder WebDAV server powered by [rclone](https://rclone.org/webdav/).

## What this is

A four-file TOS Docker application archive (`webdavdocker.tar.gz`) that installs
a WebDAV file service on TOS 7 through the App Center:

- `config.ini` — TOS application metadata (`application_type: docker`, id `webdavdocker`)
- `webdavdocker.lang` — 23-language superset (14 required by TOS)
- `webdavdocker.svg` — application icon
- `docker-compose.yml` — one service running the pinned rclone image

The service exposes **one shared folder** at `/Volume1/DockerAppData/webdavdocker/media`
over WebDAV. It is intentionally small: no web admin UI, no database and no
multi-tenant account system.

## How it works

| | |
|---|---|
| Runtime | `rclone serve webdav` from `rclone/rclone:1.76.0` (Docker Hub, unmodified, pinned by index digest) |
| Help | <https://moechz.github.io/webdav/> (rendered page built from `docs/`) |
| Open | `http://<NAS-IP>:8112/` (container port 8080) |
| Authentication | HTTP Basic, **single account** `tos`, random password generated on first start |
| Password file | `/Volume1/DockerAppData/webdavdocker/media/.webdav-password` (mode `0600`, hidden from WebDAV clients) |
| WebDAV root | `/Volume1/DockerAppData/webdavdocker/media` |
| Runs as | non-root, `user: "1000:1000"` |
| Transport | **HTTP only** — this package does not include TLS |
| Outbound traffic | **none at runtime**; Docker Hub is contacted only for the image pull at install/upgrade |
| Logs | `docker logs webdavdocker` (stdout/stderr) |

### Supported methods and clients

The server implements the WebDAV methods used by mainstream clients, including
`PROPFIND`, `OPTIONS`, `GET`, `PUT`, `DELETE`, `MKCOL`, `COPY` and `MOVE`.
Windows Explorer, macOS Finder, Linux `davfs2`/GVfs, rclone, Cyberduck, KDE
dolphin and mobile WebDAV apps can connect. On Windows, Basic authentication over
plain HTTP is disabled by default in the WebClient service; use a TLS reverse
proxy or set `BasicAuthLevel=2` if you understand the risk.

### Credentials

On first start the entrypoint writes 18 random bytes (base64) to
`.webdav-password`. To rotate it:

```bash
# stop the app, then:
rm /Volume1/DockerAppData/webdavdocker/media/.webdav-password
# start the app again; a new password is generated
```

The password is read from the file on every start, so upgrades preserve it.

## Repository layout

```text
.
├── CHANGELOG.md              # release history, one section per packaging version
├── LICENSE                   # MIT for the packaging
├── NOTICE.md                 # third-party notices, image digest, licences, CVE status
├── PRIVACY.md                # privacy policy
├── README.md                 # this file
├── TOSAppSelfTestingTool     # official TerraMaster package checker
├── docs/index.md             # rendered help page (GitHub Pages, the `help` URL)
├── scripts/
│   ├── build.sh              # stage + verify + pack one architecture
│   └── build-dual.sh         # build x86_64 and aarch64, run the official check
├── src/
│   ├── config.ini            # TOS metadata (help -> https://moechz.github.io/webdav/)
│   ├── docker-compose.yml    # image, port, volume, healthcheck, entrypoint
│   ├── entrypoint.sh         # password generation + rclone exec
│   ├── webdavdocker.lang     # 23-language store text
│   └── webdavdocker.svg      # icon
├── test/
│   ├── install-and-verify.sh # on-device E2E (needs root, destructive)
│   └── smoke.sh              # functional WebDAV gate (base URL + password file)
├── tools/verify.py           # review-standards self-check
└── tosapp.json               # build spec and translations
```

The rendered help page is published from `docs/` by GitHub Pages at
<https://moechz.github.io/webdav/>. It is the `help` value in `config.ini`, so a
change to the help text must be made in `docs/index.md` and re-checked in the
built package.

## Privacy

The full policy is [`PRIVACY.md`](PRIVACY.md), also linked from the rendered help
page that the app's Help button opens. In short:

- Everything stays on your NAS. The developer receives no files, names,
  passwords or logs.
- The running container has **no outbound connections**. The only external
  request is the anonymous Docker Hub image pull at install/upgrade.
- Logs contain client IP addresses and requested paths and are kept by
  DockerEngine's log driver, not by the app.
- The package has **no TLS**. Use it on a trusted LAN or behind a TLS reverse
  proxy. Basic authentication over plain HTTP is not confidential against a
  network sniffer.

## Notices

`rclone` is MIT-licensed. The image is used unmodified and pinned by tag and
multi-architecture digest; see [`NOTICE.md`](NOTICE.md) for the digest, the
platforms in the index and the former `ugeek/webdav` runtime. This is an
independent community package, not affiliated with rclone or TerraMaster.

## Build

```bash
scripts/build-dual.sh            # both architectures, current tosapp.json version
scripts/build-dual.sh 1.76.0-2   # explicit packaging version
scripts/build.sh 1.76.0-1 x86_64 # one architecture -> out/webdavdocker.tar.gz
```

The build stages the four files, substitutes the version/platform placeholders,
embeds `src/entrypoint.sh` into the compose file (escaping every `$` as `$$`),
removes CRLF/BOM/AppleDouble, then runs `tools/verify.py` — a review-standards
self-check covering archive layout, JSON validity, required fields, 14+ language
coverage, version consistency, Docker-Hub-only images, fixed tag/digest, reserved
and recommended host ports, non-root user, per-service healthcheck/TZ/restart,
data paths below the application data root, no `/Volume*` wildcard, comment-free
sequence blocks, `x-app-meta` position, no literal secrets and icon limits.

`build-dual.sh` also runs the official `TOSAppSelfTestingTool -c` on both
packages. Both must print `check passed`.

## Local verification

```bash
./TOSAppSelfTestingTool -c out/webdavdocker_x86_64.tar.gz
./TOSAppSelfTestingTool -c out/webdavdocker_aarch64.tar.gz
python3 ../stage.py . --timeout 300      # isolated compose run, no production data
python3 ../smoke.py . --timeout 300      # restart/log/page health probe
bash test/smoke.sh http://127.0.0.1:<staging-port> <staging data>/.webdav-password
```

`stage.py` rewrites the volumes and ports into a temporary directory, starts the
package with `docker compose`, waits for `healthy`, checks the HTTP response and
the non-root user, then removes everything. It never touches
`/Volume1/DockerAppData`.

`test/smoke.sh` is the functional gate: 401 without credentials, wrong-password
rejection, the authenticated listing, `PROPFIND`, `PUT`/`GET`/`HEAD`, `MKCOL`,
`COPY`, `MOVE`, the excluded password file and the final `DELETE` cleanup. It
takes the base URL as its first argument and reads the password from
`WEBDAV_PASSWORD` or from a password file given as the second argument.

The on-device script `test/install-and-verify.sh` installs through the official
`-i` path and deletes the app data; it is for a disposable test NAS, **not** for
a NAS that already runs the listed app.

## Data and uninstall

| Path | Contents | Removal |
|---|---|---|
| `/Volume1/DockerAppData/webdavdocker/media` | every file and folder shared over WebDAV, plus `.webdav-password` | delete through a WebDAV client, or uninstall with “delete data”, or `rm -rf /Volume1/DockerAppData/webdavdocker/` |

There is no other application data. Logs live only in Docker's log buffer. The
TOS App Center's Docker packages have no uninstall hook, so removing the package
keeps the data folder unless you explicitly delete it. To remove every trace:

```bash
# uninstall the application first, then:
rm -rf /Volume1/DockerAppData/webdavdocker/
docker rmi rclone/rclone:1.76.0          # optional, only if nothing else uses it
```

## Known vulnerability status (review item T1)

`rclone 1.76.0` (built 2026-11-06) is the newest upstream release; there is no
`v1.77.x`, and Docker Hub tags `1.76`, `1.76.0` and `latest` all resolve to the
same multi-architecture index digest, so there is no newer or rebuilt image to
move to. The pinned image is Alpine 3.24.4 with `zlib 1.3.2-r1`, which is listed
as **CVE-2026-4738** (CVSS 4.0 base 9.4) — fixed in Alpine `zlib 1.4-r0`, which
the image does not contain.

Reachability was checked on the image itself: `libz.so.1` does not contain the
`inflateBack9` symbols named by the CVE, and `rclone` is a statically linked Go
binary that does not use the system zlib. The Go toolchain finding
`CVE-2026-97054` (MaxBytesReader race) does not apply to `rclone serve webdav`,
which never calls `http.MaxBytesReader`. See [`NOTICE.md`](NOTICE.md) for the
full evidence, the reasoning against shipping a self-built image, and the
follow-up plan (re-pin when upstream publishes a rebuilt image).

## Upgrade from 1.0.0-3

- The image changed from `ugeek/webdav:amd64` to `rclone/rclone:1.76.0`.
  The old image is based on end-of-life Debian 10 and had no upstream update
  since 2022; the new one is a current Alpine 3.24 build with amd64 and arm64
  images from the same OCI index.
- Existing files stay in `/Volume1/DockerAppData/webdavdocker/media`.
- The existing `.webdav-password` is reused, so clients keep working.
- Port 8112 is unchanged.
- aarch64 is now built from the same pinned image index. A separate aarch64 App
  record is created on the developer platform because TOS tracks one record per
  architecture.

## Upgrade from 1.76.0-1

`1.76.0-2` is a packaging-only update: the help link now points at the rendered
page, the uninstall instructions and the T1 status are documented, and the
functional smoke test was added. The container image, the port (`8112`), the
volume (`…/webdavdocker/media`) and the password file are unchanged, so an
in-place upgrade keeps every client working.

## Limitations

- **Single user.** One account (`tos`) and one password. There is no per-user
  permission model; every client sees the same folder.
- **Plain HTTP only.** No certificate is generated or bundled. Terminate TLS in a
  reverse proxy if the service must cross an untrusted network.
- **No web admin UI.** Management is done with a WebDAV client and the files on
  disk.
- **No file locking across clients beyond WebDAV locks.** Applications that
  require POSIX locks (for example some database files) are not suitable.
- The root URL returns an authenticated directory listing, not a custom
  dashboard.

## Security

- Container runs as uid 1000 with no `privileged`, no `cap_add`, no host network
  and no Docker socket.
- Only port 8112 is published.
- HTTP Basic authentication is required; unauthenticated requests receive `401`.
- The password file is `0600` and excluded from WebDAV responses.
- The image is pinned by tag and digest and is rebuilt when upstream ships a
  security release.
- No TLS and no brute-force protection are included; restrict access at the NAS
  firewall or reverse proxy.

## License / branding

The packaging is MIT (see `LICENSE`). rclone is MIT. The container image is
pulled unmodified from Docker Hub. This is an independent community submission by
Moechz and is not affiliated with the rclone project or TerraMaster.
