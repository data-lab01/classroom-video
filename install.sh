#!/usr/bin/env bash
# =====================================================================
#  Classroom Video -- installer
#  Packaged by Robert Bakyayita · MIT License
#
#  Interactive:   sudo bash install.sh
#  Unattended:    sudo bash install.sh --yes --name "Uganda Martyrs University, Nkozi" \
#                      --host video.umu.ac.ug --admin-email it-admin@umu.ac.ug
#
#  Options:
#    --name  "<institution name>"   shown in the video library and on login slips
#    --host  <domain or IP>         address of the video library
#    --opencast-host <name[:port]>  address of recording/admin (default: same name on port 8443)
#    --admin-email <email>          contact of the person running the service
#    --dir   <path>                 install folder (default: /opt/classroom-video)
#    --yes                          don't ask questions; use the values given
# =====================================================================
set -euo pipefail

KIT_VERSION="1.0.0"
KIT_URL="https://github.com/data-lab01/classroom-video/archive/refs/tags/v${KIT_VERSION}.tar.gz"
DIR="/opt/classroom-video"
NAME=""; HOST=""; OCHOST=""; ADMIN=""; ASSUME_YES=0

bold() { printf '\033[1m%s\033[0m\n' "$*"; }
ok()   { printf '  \033[32m✔\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*"; }
die()  { printf '  \033[31m✘ %s\033[0m\n' "$*"; exit 1; }
ask()  {
  local q=$1 d=${2:-}
  if [ "$ASSUME_YES" = 1 ]; then REPLY=$d; return; fi
  if [ -n "$d" ]; then printf '%s [%s]: ' "$q" "$d"; else printf '%s: ' "$q"; fi
  read -r REPLY < /dev/tty || true
  REPLY=${REPLY:-$d}
}
secret() { openssl rand -hex 16 2>/dev/null || head -c 16 /dev/urandom | od -An -tx1 | tr -d ' \n'; }

while [ $# -gt 0 ]; do
  case "$1" in
    --name) NAME=$2; shift 2 ;;
    --host) HOST=$2; shift 2 ;;
    --opencast-host) OCHOST=$2; shift 2 ;;
    --admin-email) ADMIN=$2; shift 2 ;;
    --dir)  DIR=$2; shift 2 ;;
    --yes|-y) ASSUME_YES=1; shift ;;
    -h|--help) sed -n '2,18p' "$0"; exit 0 ;;
    *) die "Unknown option: $1 (see --help)" ;;
  esac
done

echo; bold "Classroom Video ${KIT_VERSION} installer"; echo "  packaged by Robert Bakyayita"; echo

# ---------------------------------------------------------------- checks
bold "1/6  Checking this server"
[ "$(id -u)" = 0 ] || die "Please run as root:  sudo bash install.sh"

if ! command -v docker >/dev/null 2>&1; then
  warn "Docker is not installed."
  ask "Install Docker now using the official script? (y/n)" "y"
  [[ "$REPLY" =~ ^[Yy] ]] || die "Docker is required. Install it, then run this again."
  curl -fsSL https://get.docker.com | sh
fi
docker info >/dev/null 2>&1 || die "Docker is installed but not running. Start it:  systemctl start docker"
docker compose version >/dev/null 2>&1 || die "The Docker Compose plugin is missing. Install the package 'docker-compose-plugin'."
ok "Docker $(docker version --format '{{.Server.Version}}') with Compose"
ok "CPU: $(nproc 2>/dev/null || echo '?') cores, $(docker info --format '{{.Architecture}}' 2>/dev/null || uname -m)"

MEM_GB=$(awk '/MemTotal/ {printf "%d", $2/1024/1024 + 0.5}' /proc/meminfo 2>/dev/null || echo 0)
if   [ "$MEM_GB" -ge 8 ]; then ok "Memory: ${MEM_GB} GB"
elif [ "$MEM_GB" -ge 6 ]; then warn "Memory: ${MEM_GB} GB -- works for a small department; 8 GB+ recommended."
else die "Memory: ${MEM_GB} GB -- Classroom Video needs at least 6 GB (8 GB recommended)."; fi

FREE_GB=$(df -Pk /var/lib/docker 2>/dev/null | awk 'NR==2 {printf "%d", $4/1024/1024}' || true)
[ "${FREE_GB:-0}" -ge 100 ] && ok "Free disk: ${FREE_GB} GB" \
  || warn "Free disk: ${FREE_GB:-?} GB -- videos need room: one hour of lecture takes about 1-2 GB. 200 GB+ recommended."

# The search engine Opencast uses needs this kernel setting
if [ "$(sysctl -n vm.max_map_count 2>/dev/null || echo 262144)" -lt 262144 ]; then
  sysctl -q -w vm.max_map_count=262144
  echo "vm.max_map_count=262144" > /etc/sysctl.d/99-classroom-video.conf
  ok "Kernel setting vm.max_map_count raised to 262144 (needed by the search engine)"
fi

port_busy() {
  if command -v ss >/dev/null 2>&1; then ss -ltnH "sport = :$1" 2>/dev/null | grep -q .
  else netstat -ltn 2>/dev/null | awk '{print $4}' | grep -qE "[:.]$1\$"; fi
}
BUSY=""
for p in 80 443 8443; do
  if port_busy "$p" && ! docker ps --format '{{.Names}}' | grep -qx 'classroom-video-net'; then BUSY="$BUSY $p"; fi
done
[ -z "$BUSY" ] && ok "Ports 80, 443 and 8443 are free" || die "Port(s)$BUSY are already in use by another program. Free them, then run this again."
owner=$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project.working_dir"}}' classroom-video 2>/dev/null || true)
if [ -n "$owner" ] && [ "$owner" != "$DIR" ]; then
  die "Classroom Video already runs from $owner. Use that folder (--dir $owner), or uninstall it there first."
fi

# ---------------------------------------------------------------- settings
echo; bold "2/6  Settings"
DEFAULT_IP=$(hostname -I 2>/dev/null | awk '{print $1}' || true)
if [ -f "$DIR/.env" ]; then
  ok "Existing installation found in $DIR -- keeping its settings."
  NAME=$(grep '^INSTITUTION_NAME=' "$DIR/.env" | cut -d= -f2- || true)
  HOST=$(grep '^VIDEO_HOST=' "$DIR/.env" | cut -d= -f2- || true)
  OCHOST=$(grep '^OPENCAST_HOST=' "$DIR/.env" | cut -d= -f2- || true)
  EXISTING=1
else
  EXISTING=0
  [ -n "$NAME" ]  || { ask "Institution name" "Uganda Martyrs University, Nkozi"; NAME=$REPLY; }
  [ -n "$HOST" ]  || { ask "Web address of the video library (domain name, or this server's IP)" "${DEFAULT_IP:-localhost}"; HOST=$REPLY; }
  HOST=${HOST#http://}; HOST=${HOST#https://}; HOST=${HOST%%/*}
  [ -n "$OCHOST" ] || { ask "Address for recording and administration" "${HOST}:8443"; OCHOST=$REPLY; }
  [ -n "$ADMIN" ] || { ask "Email address of the person running the service" "it-admin@${HOST#*.}"; ADMIN=$REPLY; }
fi
OCHOST=${OCHOST#http://}; OCHOST=${OCHOST#https://}; OCHOST=${OCHOST%%/*}
[ -n "$NAME" ] && [ -n "$HOST" ] && [ -n "$OCHOST" ] || die "Institution name and web addresses are required."
[[ "$NAME" != *'"'* ]] || die "Please don't use double quotes in the institution name."
[ "$HOST" != "$OCHOST" ] || die "The library and Opencast need different addresses (for example ${HOST} and ${HOST}:8443)."
if [[ "$HOST" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  LAN_IP=$HOST; warn "Using an IP address: browsers will show a one-time certificate warning on each address. A domain name avoids this."
else
  LAN_IP=localhost
  RESOLVED=$(getent hosts "$HOST" 2>/dev/null | awk '{print $1; exit}' || true)
  [ -n "$RESOLVED" ] && ok "$HOST resolves to $RESOLVED" || warn "$HOST does not resolve yet. Create a DNS record pointing to this server, or HTTPS will not work."
fi
ok "Institution:  $NAME"
ok "Library:      https://$HOST"
ok "Opencast:     https://$OCHOST   (recording, editor, administration)"

# ---------------------------------------------------------------- files
echo; bold "3/6  Preparing $DIR"
mkdir -p "$DIR"
if [ ! -f "$DIR/docker-compose.yml" ]; then
  if [ -f "$(dirname "$0")/docker-compose.yml" ] && [ "$(cd "$(dirname "$0")" && pwd)" != "$DIR" ]; then
    cp -r "$(dirname "$0")"/. "$DIR"/
  else
    curl -fsSL "$KIT_URL" | tar -xz --strip-components=1 -C "$DIR"
  fi
fi
cd "$DIR"
chmod +x manage.sh install.sh 2>/dev/null || true
mkdir -p branding
ok "Kit files ready"

if [ "$EXISTING" = 0 ]; then
  cp .env.example .env
  sed -i \
    -e "s|^INSTITUTION_NAME=.*|INSTITUTION_NAME=${NAME//|/\\|}|" \
    -e "s|^VIDEO_HOST=.*|VIDEO_HOST=${HOST}|" \
    -e "s|^OPENCAST_HOST=.*|OPENCAST_HOST=${OCHOST}|" \
    -e "s|^ADMIN_EMAIL=.*|ADMIN_EMAIL=${ADMIN}|" \
    -e "s|^EMAIL_DOMAIN=.*|EMAIL_DOMAIN=${HOST#*.}|" \
    -e "s|^LAN_IP=.*|LAN_IP=${LAN_IP}|" .env
  for k in ADMIN_PASSWORD SYSTEM_PASSWORD DB_PASSWORD DB_ROOT_PASSWORD LIBRARY_DB_PASSWORD LIBRARY_SEARCH_KEY LIBRARY_TRUSTED_KEY LTI_SECRET; do
    sed -i "s|^${k}=.*|${k}=$(secret)|" .env
  done
  sed -i "s|^SSO_COOKIE_SECRET=.*|SSO_COOKIE_SECRET=$(secret)|" .env   # 32 characters, as the sign-in proxy requires
  [[ "$LAN_IP" != localhost ]] && sed -i "s|^EMAIL_DOMAIN=.*|EMAIL_DOMAIN=|" .env
  # Maintainers only: test a locally built image
  [ -n "${CV_IMAGE:-}" ] && echo "IMAGE=${CV_IMAGE}" >> .env
  [ -n "${CV_VERSION:-}" ] && echo "VERSION=${CV_VERSION}" >> .env
  chmod 600 .env
  ok "Settings and new passwords saved to $DIR/.env (readable by root only)"
fi

# ---------------------------------------------------------------- start
echo; bold "4/6  Downloading (first time: about 3 GB) and starting"
docker compose pull -q --ignore-pull-failures 2>/dev/null || docker compose pull -q
docker compose up -d
ok "Containers started"

echo; bold "5/6  Waiting for Opencast to finish starting (2-5 minutes the first time)"
ready=0
for i in $(seq 1 90); do
  st=$(./manage.sh status 2>/dev/null || true)
  if grep -q "Opencast is answering" <<<"$st"; then
    ready=1; break
  fi
  printf '\r  ... %d s' $((i * 10)); sleep 10
done; echo
[ "$ready" = 1 ] && ok "Opencast is running" || warn "Opencast is still starting -- check later with:  ./manage.sh status"

echo; bold "6/6  Video library start page"
./manage.sh home-page >/dev/null 2>&1 && ok "Start page and \"Courses\" section created" || warn "Run  ./manage.sh home-page  once Opencast is running."

ADMINPW=$(grep '^ADMIN_PASSWORD=' .env | cut -d= -f2-)
echo
bold "Done! Classroom Video is running."
echo "  Video library:      https://$HOST"
echo "  Opencast admin:     https://$OCHOST   user: admin   password: $ADMINPW"
echo "                      (also the library's administrator; the password is in $DIR/.env)"
echo "  Add accounts:       ./manage.sh add-users lecturers.txt lecturer   (one ID per line)"
echo "                      ./manage.sh add-users students.txt student"
echo "  University login:   docs/SINGLE-SIGN-ON.md      Moodle:  ./manage.sh moodle"
echo "  Manage:             cd $DIR && ./manage.sh help"
echo
