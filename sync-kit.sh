#!/usr/bin/env bash
# Maintainer helper: copy the deployment kit into video/kit/ before building the image.
set -e; cd "$(dirname "$0")"
find video/kit -mindepth 1 -delete 2>/dev/null || true
mkdir -p video/kit/branding
cp docker-compose.yml Caddyfile opencast-login.html .env.example install.sh manage.sh README.md CHANGELOG.md LICENSE video/kit/
cp -r docs video/kit/
cp branding/README.md video/kit/branding/
echo "video/kit/ updated"
