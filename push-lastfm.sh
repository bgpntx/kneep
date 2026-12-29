#!/usr/bin/env bash
set -euo pipefail

# Sends the Last.fm user and API key from 1Password to the server, where nginx
# adds them to the /lastfm/ requests. Run it on the Mac, once per key change:
#   LASTFM_USERNAME=... LASTFM_API_KEY=op://Personal/lastfm/credential op run -- ./push-lastfm.sh SSH_HOST

host=${1:?usage: push-lastfm.sh SSH_HOST}
fail() { echo "push-lastfm: $1, nothing changed" >&2; exit 1; }
[[ ${LASTFM_USERNAME-} =~ ^[A-Za-z0-9_-]+$ ]] || fail "LASTFM_USERNAME is missing or malformed"
[[ ${LASTFM_API_KEY-} =~ ^[0-9a-f]{32}$ ]] || fail "LASTFM_API_KEY is missing or malformed"

# On stdin, so that the key does not show up in the process list.
printf 'set $args "$args&user=%s&api_key=%s";\n' "$LASTFM_USERNAME" "$LASTFM_API_KEY" |
    ssh -o BatchMode=yes "$host" '
        set -eu
        umask 077
        dir=/nvme1/ssl/lastfm    # on the pool that Ubuntu and FreeBSD share
        mkdir -p "$dir"
        cat > "$dir/lastfm.conf.new"
        mv "$dir/lastfm.conf.new" "$dir/lastfm.conf"
        if [ "$(uname -s)" = FreeBSD ]; then
            sudo nginx -t
            sudo service nginx reload
        else
            docker exec jukebox-web nginx -s reload
        fi
    '
echo "push-lastfm: installed"
