#!/usr/bin/env bash
# ===========================================================================
# Functional smoke test for the WebDAV Server TOS package.
#
# Usage:  bash test/smoke.sh [http://127.0.0.1:8112] [password-file]
#
#   WEBDAV_PASSWORD   password for the `tos` account; wins over the file.
#   password-file     defaults to
#                     /Volume1/DockerAppData/webdavdocker/media/.webdav-password
#
# The staging run passes the temporary data folder's password file explicitly,
# so the gate never needs the production folder.
#
# It proves what a WebDAV file service must do after installation, not just
# that a port answers:
#   1. an unauthenticated request is rejected with 401 (auth is enforced),
#   2. a wrong password is rejected,
#   3. the documented account (`tos`) gets the authenticated directory listing,
#   4. PROPFIND Depth:1 returns a multistatus document,
#   5. a file can be uploaded with PUT and read back with GET/HEAD,
#   6. a collection can be created with MKCOL,
#   7. COPY and MOVE work,
#   8. the uploaded files show up in the directory listing,
#   9. the password file is NOT downloadable (--exclude rule),
#  10. everything created by the test is deleted again.
#
# Exit code 0 only when every check passes. Any non-zero exit fails the gate.
# ===========================================================================
set -u

BASE="${1:-http://127.0.0.1:8112}"
BASE="${BASE%/}"
PW="${WEBDAV_PASSWORD:-}"
PW_FILE="${2:-/Volume1/DockerAppData/webdavdocker/media/.webdav-password}"
USER_NAME="tos"

# docker CLI used only to locate the container's /media mount (staging data
# folder). On the NAS the binary is not in PATH for every user, so fall back to
# the DockerEngine path and passwordless sudo.
run_docker() {
    if [ -n "${DOCKER_BIN:-}" ]; then
        "$DOCKER_BIN" "$@"
    elif command -v docker >/dev/null 2>&1; then
        docker "$@"
    elif [ -x /Volume1/@apps/DockerEngine/dockerd/bin/docker ]; then
        sudo -n /Volume1/@apps/DockerEngine/dockerd/bin/docker "$@"
    else
        return 1
    fi
}

# read_password <file> -> prints the file; tries sudo for root-owned staging dirs
read_password() {
    if [ -r "$1" ]; then
        cat "$1"
    elif command -v sudo >/dev/null 2>&1; then
        sudo -n cat "$1" 2>/dev/null
    fi
}

if [ -z "$PW" ] && [ -n "${2:-}" ] && [ -e "$2" ]; then
    PW="$(read_password "$2")"
fi
if [ -z "$PW" ]; then
    # Discover the published container's /media bind mount and read the
    # password file from there. This is what makes the gate work in staging,
    # where the data folder is a temporary directory instead of the production
    # path.
    PORT="$(printf '%s' "$BASE" | sed -n 's#.*:\([0-9][0-9]*\)/*$#\1#p')"
    if [ -n "$PORT" ] && command -v run_docker >/dev/null 2>&1; then
        for id in $(run_docker ps --filter "publish=$PORT" --format '{{.ID}}' 2>/dev/null); do
            media="$(run_docker inspect --format '{{range .Mounts}}{{.Source}}={{.Destination}} {{end}}' \
                     "$id" 2>/dev/null | tr ' ' '\n' | sed -n 's#^\(.*\)=/media$#\1#p' | head -1)"
            if [ -n "$media" ] && [ -e "$media/.webdav-password" ]; then
                PW="$(read_password "$media/.webdav-password")"
                [ -n "$PW" ] && break
            fi
        done
    fi
fi
if [ -z "$PW" ] && [ -r "$PW_FILE" ]; then
    PW="$(read_password "$PW_FILE")"
fi
if [ -z "$PW" ]; then
    echo "  [FAIL] no password: set WEBDAV_PASSWORD, pass a readable password file,"
    echo "         or run where the container and its /media mount are visible"
    echo "SMOKE FAILED"
    exit 1
fi

FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

say() { printf '  [smoke] %s\n' "$*"; }
ok()  { printf '  [ OK ] %s\n' "$*"; }
bad() { printf '  [FAIL] %s\n' "$*"; FAIL=1; }

# code <curl args...> -> prints HTTP status code
code() {
    curl -sS -m 20 -o "$TMP/body" -w '%{http_code}' "$@" 2>/dev/null || printf '000'
}

auth() { code -u "$USER_NAME:$PW" "$@"; }

smoke_file="tos-smoke.txt"
copy_file="tos-smoke-copy.txt"
move_file="tos-smoke-moved.txt"
smoke_dir="tos-smoke-dir"

cleanup() {
    auth -X DELETE "$BASE/$smoke_file" >/dev/null 2>&1 || true
    auth -X DELETE "$BASE/$copy_file" >/dev/null 2>&1 || true
    auth -X DELETE "$BASE/$move_file" >/dev/null 2>&1 || true
    auth -X DELETE "$BASE/$smoke_dir" >/dev/null 2>&1 || true
}
trap 'cleanup; rm -rf "$TMP"' EXIT

say "base URL: $BASE"

# --- 1. authentication required ---------------------------------------------
C="$(code "$BASE/")"
if [ "$C" = "401" ]; then
    ok "unauthenticated request rejected with 401 (auth is enforced)"
else
    bad "unauthenticated GET / returned $C, expected 401"
fi

# --- 2. wrong password rejected ---------------------------------------------
C="$(code -u "$USER_NAME:definitely-not-the-password" "$BASE/")"
if [ "$C" = "401" ]; then
    ok "wrong password rejected with 401"
else
    bad "wrong password returned $C, expected 401"
fi

# --- 3. authenticated directory listing -------------------------------------
C="$(auth "$BASE/")"
SIZE="$(wc -c < "$TMP/body" 2>/dev/null | tr -d ' ')"
if [ "$C" = "200" ] && [ "${SIZE:-0}" -gt 100 ] && grep -qi 'webdav\|<html\|<pre\|<table' "$TMP/body"; then
    ok "authenticated GET / returns the directory listing (HTTP 200, ${SIZE} bytes)"
else
    bad "authenticated GET / failed (HTTP $C, ${SIZE:-0} bytes)"
fi

# --- 4. PROPFIND -------------------------------------------------------------
C="$(auth -X PROPFIND -H 'Depth: 1' "$BASE/")"
if [ "$C" = "207" ] && grep -qi 'multistatus' "$TMP/body"; then
    ok "PROPFIND Depth:1 returns 207 multistatus"
else
    bad "PROPFIND returned $C (expected 207 multistatus)"
fi

# --- 5. PUT + GET + HEAD -----------------------------------------------------
CONTENT="webdav-tos-smoke-$(date +%s)"
C="$(auth -X PUT --data-binary "$CONTENT" "$BASE/$smoke_file")"
case "$C" in
    200|201|204) ok "PUT /$smoke_file accepted (HTTP $C)" ;;
    *)           bad "PUT /$smoke_file returned $C" ;;
esac

C="$(auth "$BASE/$smoke_file")"
if [ "$C" = "200" ] && [ "$(cat "$TMP/body")" = "$CONTENT" ]; then
    ok "GET /$smoke_file returns the uploaded bytes"
else
    bad "GET /$smoke_file returned $C or different content"
fi

C="$(auth -I "$BASE/$smoke_file")"
if [ "$C" = "200" ]; then
    ok "HEAD /$smoke_file returns 200"
else
    bad "HEAD /$smoke_file returned $C"
fi

# --- 6. MKCOL ----------------------------------------------------------------
C="$(auth -X MKCOL "$BASE/$smoke_dir")"
case "$C" in
    200|201|204) ok "MKCOL /$smoke_dir created a collection (HTTP $C)" ;;
    *)           bad "MKCOL /$smoke_dir returned $C" ;;
esac

# --- 7. COPY + MOVE ----------------------------------------------------------
C="$(auth -X COPY -H "Destination: $BASE/$copy_file" "$BASE/$smoke_file")"
case "$C" in
    200|201|204) ok "COPY created /$copy_file (HTTP $C)" ;;
    *)           bad "COPY returned $C" ;;
esac

C="$(auth -X MOVE -H "Destination: $BASE/$move_file" "$BASE/$copy_file")"
case "$C" in
    200|201|204) ok "MOVE renamed it to /$move_file (HTTP $C)" ;;
    *)           bad "MOVE returned $C" ;;
esac

# --- 8. listing reflects the files ------------------------------------------
C="$(auth -X PROPFIND -H 'Depth: 1' "$BASE/")"
if [ "$C" = "207" ] && grep -q "$smoke_file" "$TMP/body" && grep -q "$move_file" "$TMP/body"; then
    ok "PROPFIND lists the files created by this test"
else
    bad "PROPFIND does not list the test files (HTTP $C)"
fi

# --- 9. password file is not served ----------------------------------------
C="$(auth "$BASE/.webdav-password")"
if [ "$C" = "404" ]; then
    ok "password file is not downloadable (HTTP 404)"
else
    bad "GET /.webdav-password returned $C, expected 404"
fi

# --- 10. delete --------------------------------------------------------------
for f in "$smoke_file" "$move_file" "$smoke_dir"; do
    C="$(auth -X DELETE "$BASE/$f")"
    case "$C" in
        200|204) ok "DELETE /$f removed the test object (HTTP $C)" ;;
        *)       bad "DELETE /$f returned $C" ;;
    esac
done
C="$(auth -X PROPFIND -H 'Depth: 1' "$BASE/")"
if [ "$C" = "207" ] && ! grep -q "$smoke_file" "$TMP/body"; then
    ok "the WebDAV root is clean again"
else
    bad "test files are still listed after DELETE"
fi

if [ "$FAIL" = 0 ]; then
    echo "SMOKE OK"
    exit 0
fi
echo "SMOKE FAILED"
exit 1
