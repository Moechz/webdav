---
title: WebDAV Server for TerraMaster TOS
---

# WebDAV Server for TerraMaster TOS 7

This package turns one folder on your NAS into a WebDAV share, so Windows,
macOS, Linux and mobile clients can read and write it over HTTP. It runs the
upstream **rclone 1.76.0** WebDAV server in a Docker container, published as a
TerraMaster App Center application.

This page is the end-user help document for the package. It is also the target
of the `help` field in the application metadata.

## Install

1. Open **App Center**, search for **WebDAV Server**, and press **Install**.
   DockerEngine is required.
2. The application data folder is created at
   `/Volume1/DockerAppData/webdavdocker/`. The WebDAV root is the `media`
   subfolder.
3. Start the application. The first start generates the account password.

## Open and sign in

- Open `http://<NAS-IP>:8112/` or press **Open** in App Center.
- Username: **`tos`**
- Password: the contents of
  `/Volume1/DockerAppData/webdavdocker/media/.webdav-password`

Read the password from a shell on the NAS (it is not shown in the App Center):

```bash
cat /Volume1/DockerAppData/webdavdocker/media/.webdav-password
```

The root URL returns an authenticated directory listing. There is no dashboard
and no administration page.

## Connect a client

| Client | Address |
|---|---|
| Windows Explorer / `net use` | `\\<NAS-IP>\DavWWWRoot` or `net use Z: http://<NAS-IP>:8112/ /user:tos <password>` |
| macOS Finder | **Go → Connect to Server** → `http://<NAS-IP>:8112/` |
| Linux (davfs2 / GVfs) | `davfs2` mount or `gio mount http://tos@<NAS-IP>:8112/` |
| rclone | `rclone lsf :webdav: --webdav-url http://<NAS-IP>:8112/ --webdav-user tos --webdav-pass <password>` |
| Cyberduck / KDE dolphin / mobile WebDAV apps | New WebDAV connection, host `<NAS-IP>`, port `8112`, path `/` |

On Windows, the WebClient service refuses Basic authentication over plain HTTP
unless `BasicAuthLevel` is raised; a TLS reverse proxy is the safer option.

The server implements the standard methods `OPTIONS`, `PROPFIND`, `GET`, `HEAD`,
`PUT`, `DELETE`, `MKCOL`, `COPY`, `MOVE` and `LOCK`/`UNLOCK`.

## Data, backup and uninstall

| Path | Contents |
|---|---|
| `/Volume1/DockerAppData/webdavdocker/media` | every file and folder shared over WebDAV, plus the hidden password file |

- **Backup:** copy that folder, or sync it with any of your usual backup jobs.
- **Uninstall:** App Center → WebDAV Server → **Uninstall**. TOS Docker
  applications have no uninstall hook, so the data folder is kept unless you
  choose **delete data** during uninstall. To remove everything yourself:

```bash
# stop and remove the application first, then:
rm -rf /Volume1/DockerAppData/webdavdocker/
```

There is no other application data. Logs go to Docker's log buffer
(`docker logs webdavdocker`) and are removed with the container.

## Rotate the password

```bash
# stop the application, then:
rm /Volume1/DockerAppData/webdavdocker/media/.webdav-password
# start it again: a new random password is written
```

Existing clients must be reconfigured with the new password. Files are not
affected.

## Privacy

The application runs entirely on your NAS. The developer receives nothing: no
files, folder names, passwords or logs. There is no telemetry and no account.
The container makes no outbound connections while it runs; Docker Hub is
contacted only for the image pull at install or upgrade. The full policy is in
[PRIVACY.md](https://github.com/Moechz/webdav/blob/main/PRIVACY.md).

## Security

- The container runs as uid 1000, with no privileged mode, no extra capabilities,
  no host network and no Docker socket.
- HTTP Basic authentication is required for every request; unauthenticated
  requests get `401 Unauthorized`.
- The password file is mode `0600` and is excluded from WebDAV responses.
- **No TLS.** Plain HTTP over an untrusted network exposes the password and the
  transferred data. Use a trusted LAN, or put a TLS reverse proxy (for example a
  NAS reverse-proxy package) in front of port 8112.
- There is no brute-force protection in the app; restrict port 8112 at the
  firewall or reverse proxy.

## Troubleshooting

| Symptom | Check |
|---|---|
| Client asks for the password again | Username must be `tos`; copy the password from the file above. |
| `401 Unauthorized` in a browser | Expected until you sign in. If credentials are correct but it persists, the password file may be unreadable: `ls -l /Volume1/DockerAppData/webdavdocker/media/.webdav-password`. |
| `403` or `500` on upload | The folder must be writable by uid 1000. The installer sets the ownership; re-check with `ls -ld /Volume1/DockerAppData/webdavdocker/media`. |
| App will not start | `docker logs webdavdocker`; make sure port 8112 is not used by another running application. |
| Files written directly on the NAS appear late | The directory cache is 10 seconds. |

## Links

- rclone WebDAV documentation: <https://rclone.org/webdav/>
- Source repository and release notes: <https://github.com/Moechz/webdav>
- Privacy policy: <https://github.com/Moechz/webdav/blob/main/PRIVACY.md>
- Third-party notices: <https://github.com/Moechz/webdav/blob/main/NOTICE.md>
- Support: moechz@163.com
