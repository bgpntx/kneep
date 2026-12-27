#!/usr/bin/env bash
set -euo pipefail

# Installs the certificate for navidrome.vps.pw (certificate chain and private
# key, PEM, on stdin) and reloads nginx if it changed.
#
# Caddy on the Pi obtains and renews this certificate but passes the TLS
# through to this host, so nginx here has to present it. The Pi sends it daily
# (push-nest-cert.sh in the raspie repo); its ssh key may only run this script.

name=navidrome.vps.pw
dir=/nvme1/ssl/$name    # on the pool that Ubuntu and FreeBSD share

umask 077
new=$(mktemp -d)
trap 'rm -rf "$new"' EXIT

head -c 65536 > "$new/in"
sed -n '/^-----BEGIN CERTIFICATE-----$/,/^-----END CERTIFICATE-----$/p' "$new/in" > "$new/fullchain.pem"
sed -n '/^-----BEGIN .*PRIVATE KEY-----$/,/^-----END .*PRIVATE KEY-----$/p' "$new/in" > "$new/privkey.pem"

fail() { echo "install-cert: $1, nothing changed" >&2; exit 1; }
openssl x509 -in "$new/fullchain.pem" -noout 2>/dev/null || fail "no certificate on stdin"
openssl x509 -in "$new/fullchain.pem" -noout -checkend 0 >/dev/null || fail "the certificate has expired"
openssl x509 -in "$new/fullchain.pem" -noout -checkhost "$name" | grep -q 'does match' || fail "the certificate is not for $name"
[ "$(openssl x509 -in "$new/fullchain.pem" -noout -pubkey)" = "$(openssl pkey -in "$new/privkey.pem" -pubout 2>/dev/null)" ] ||
    fail "the key does not match the certificate"

if cmp -s "$new/fullchain.pem" "$dir/fullchain.pem" && cmp -s "$new/privkey.pem" "$dir/privkey.pem"; then
    echo "install-cert: unchanged"
    exit
fi

mkdir -p "$dir"
for f in fullchain.pem privkey.pem; do
    cp "$new/$f" "$dir/$f.new"
    mv "$dir/$f.new" "$dir/$f"
done

if [ "$(uname -s)" = FreeBSD ]; then
    sudo service nginx reload
else
    docker exec jukebox-web nginx -s reload
fi
echo "install-cert: installed, $(openssl x509 -in "$dir/fullchain.pem" -noout -enddate)"
