#!/usr/bin/env bash
set -euo pipefail

# Deploys the checkout this script lives in: rebuilds the frontend and applies
# changed nginx / Navidrome config. Run it after updating the checkout.
#
# The containers belong to a compose project this script does not create:
# ./docker-compose.yml if it exists (standalone install), otherwise
# ../docker-compose.yml (the checkout is a subdirectory of a larger stack).
# The Navidrome image is never rebuilt here.
#
# On FreeBSD there are no containers: nginx and Navidrome are native services,
# only the frontend build still runs in one.

cd "$(dirname "$0")"
[ -f docker-compose.yml ] || export COMPOSE_FILE=../docker-compose.yml

# The last commit deployed successfully. Comparing against it, not against the
# previous checkout, also applies a change whose deploy failed halfway.
DEPLOYED=refs/deploy/kneep
changed() {
    git rev-parse -q --verify "$DEPLOYED" >/dev/null && ! git diff --quiet "$DEPLOYED" HEAD -- "$@"
}

echo ">>> Building frontend..."
# Built in a container, so the host needs no Node. Built into dist.new and then
# synced: nginx bind-mounts dist/, so the directory itself must stay in place,
# and a failed build must not leave the site empty.
docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -v "$PWD":/app -w /app node:24-alpine \
    sh -c 'npm ci && npm run build -- --outDir dist.new --emptyOutDir'
mkdir -p dist
rsync -a --delete dist.new/ dist/
rm -rf dist.new

if [ "$(uname -s)" = FreeBSD ]; then
    # nginx reads a copy with this host's paths and ports.
    conf=/usr/local/etc/nginx/kneep.conf
    new=$(mktemp)
    trap 'rm -f "$new"' EXIT
    {
        echo "# Generated from nginx.default.conf by kneep/rebuild.sh, do not edit."
        sed -e 's|http://navidrome:4533|http://127.0.0.1:4534|' \
            -e 's|listen 80;|listen 8081;|' \
            -e 's|listen \[::\]:80;|listen [::]:8081;|' \
            -e 's|/etc/nginx/ssl/navidrome.vps.pw/|/nvme1/ssl/navidrome.vps.pw/|' \
            -e 's|/etc/nginx/ssl/|/usr/local/etc/ssl/nest/|' \
            -e 's|/etc/nginx/lastfm/|/nvme1/ssl/lastfm/|' \
            -e "s|/usr/share/nginx/html|$PWD/dist|" \
            nginx.default.conf
    } > "$new"
    if ! cmp -s "$new" "$conf"; then
        echo ">>> nginx config changed: checking it, then reloading nginx..."
        [ ! -e "$conf" ] || sudo cp -p "$conf" "$conf.old"
        sudo install -m 644 "$new" "$conf"
        if ! sudo nginx -t; then
            [ ! -e "$conf.old" ] || sudo mv "$conf.old" "$conf"
            exit 1
        fi
        sudo service nginx reload
    fi

    # Navidrome reads navidrome.toml from this checkout; what differs on this
    # host is set in /usr/local/etc/navidrome/env.
    if changed navidrome.toml; then
        echo ">>> navidrome.toml changed: restarting navidrome (playback stops)..."
        # The daemon keeps the output it is started with, and an ssh session
        # (Jenkins) would wait for it forever.
        sudo service navidrome restart </dev/null >/dev/null 2>&1
        sudo service navidrome status
    fi

    if changed Dockerfile; then
        echo ">>> Dockerfile changed: if the Navidrome version did, update the navidrome package too."
        echo "    Both systems share one database, so the versions must match."
    fi

    git update-ref "$DEPLOYED" HEAD
    echo "✅ Deployed $(git rev-parse --short HEAD)."
    exit
fi

# Both config files are bind-mounted as single files and git replaces them on
# update, so the containers keep seeing the old file until they are restarted.
if changed nginx.default.conf; then
    echo ">>> nginx.default.conf changed: checking it, then restarting jukebox-web..."
    docker compose run --rm --no-deps -T jukebox-web nginx -t
    docker compose restart jukebox-web
fi

if changed navidrome.toml; then
    echo ">>> navidrome.toml changed: restarting navidrome (playback stops)..."
    docker compose restart navidrome
fi

if changed Dockerfile; then
    echo ">>> Dockerfile changed: the Navidrome image is NOT rebuilt by this script."
    echo "    Apply it by hand: docker compose up -d --build navidrome"
fi

git update-ref "$DEPLOYED" HEAD
echo "✅ Deployed $(git rev-parse --short HEAD)."
