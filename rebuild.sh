#!/usr/bin/env bash
set -euo pipefail

# Deploys the checkout this script lives in: rebuilds the frontend and applies
# changed nginx / Navidrome config. Run it after updating the checkout.
#
# The containers belong to a compose project this script does not create:
# ./docker-compose.yml if it exists (standalone install), otherwise
# ../docker-compose.yml (the checkout is a subdirectory of a larger stack).
# The Navidrome image is never rebuilt here.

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
