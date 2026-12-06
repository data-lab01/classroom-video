#!/usr/bin/env bash
# Classroom Video -- management commands. Packaged by Robert Bakyayita.   Run  ./manage.sh help
set -euo pipefail
cd "$(dirname "$0")"
DC="docker compose"
ok()   { printf '  \033[32m✔\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*"; }
die()  { printf '  \033[31m✘ %s\033[0m\n' "$*"; exit 1; }
env_get() { grep -E "^$1=" .env 2>/dev/null | tail -1 | cut -d= -f2- || true; }
[ -f .env ] || [ "${1:-help}" = help ] || die "No .env here. Run  sudo bash install.sh  first."
MODE=$(env_get AUTH_MODE); MODE=${MODE:-local}
USERS="docker exec -i classroom-video /opt/classroom/classroom-users"
LIBRARY_SERVICES="library library-worker course-pages"

# Opencast answers some pages early while it starts; its API with the admin login only once it is ready
oc_up() { docker exec classroom-video sh -c 'curl -fs -o /dev/null -u "admin:$ORG_OPENCASTPROJECT_SECURITY_ADMIN_PASS" "http://localhost:8080/api/series?limit=1"' 2>/dev/null; }
need_up() { oc_up || die "Opencast is not running (yet). Check:  ./manage.sh status"; }
need_local() {
  [ "$MODE" = local ] && return
  die "This server uses university single sign-on (AUTH_MODE=sso): accounts are managed in Classroom Identity
     (there:  ./manage.sh add-users <file> student|lecturer). Only the 'admin' account lives here."
}

cmd_help() { cat <<'EOF'
Classroom Video -- ./manage.sh <command>

  status                        Show what is running, addresses and disk use
  add-users <file> <role>       Create accounts (role: student, lecturer or admin) from a file with one
                                "ID[,Full name[,email]]" per line; prints passwords and printable login slips
  reset-password <user>         Give someone a new password
  remove-user <user>            Delete an account (their videos stay)
  list-users                    List accounts
  admin-password                Show the 'admin' login for Opencast and the library
  moodle                        Show what to enter in Moodle to show course videos there (LTI)
  apply                         Apply changes made in .env (name, colours, sign-in, Moodle, logo)
  home-page                     Create the library's start page and "Courses" section (done by install.sh)
  logs [all]                    Show Opencast's log (or every service's)
  backup [--no-media]           Save databases, settings and videos to backups/
  restore <backup-folder>       Restore a backup made with 'backup'
  update                        Download newer images and restart
  start | stop | restart        Start, stop or restart everything
  uninstall [--purge]           Remove the containers (--purge also deletes ALL videos and accounts)

Accounts made here are only used when AUTH_MODE=local. With AUTH_MODE=sso people sign in with their
university account through Classroom Identity; lecturer/staff roles there may upload and record.
EOF
}

restart_library() {
  $DC up -d --no-deps --force-recreate library-config >/dev/null 2>&1; $DC restart $LIBRARY_SERVICES >/dev/null 2>&1 || true
  $DC run --rm --no-deps library known-groups upsert /etc/tobira/known-groups.json >/dev/null 2>&1 || true
}

cmd_status() {
  $DC ps --format 'table {{.Service}}\t{{.Status}}'
  echo
  local vh oh; vh=$(env_get VIDEO_HOST); oh=$(env_get OPENCAST_HOST)
  echo "  Video library:   https://$vh"
  echo "  Opencast:        https://$oh   (Studio: /studio  admin: /admin-ui)"
  echo "  Sign-in:         $([ "$MODE" = sso ] && echo "university single sign-on ($(env_get SSO_ISSUER_URL))" || echo "accounts made with ./manage.sh add-users")"
  if oc_up; then ok "Opencast is answering"; else warn "Opencast is not answering yet (it takes 2-5 minutes to start)"; fi
  if docker exec classroom-video curl -fs -o /dev/null http://localhost:3080/ 2>/dev/null; then ok "Video library is answering"; else warn "Video library is not answering"; fi
  local used; used=$(docker exec classroom-video du -sh /data 2>/dev/null | cut -f1 || echo '?')
  echo "  Videos and files: $used    Free disk: $(df -h /var/lib/docker 2>/dev/null | awk 'NR==2 {print $4}')"
}

cmd_add_users() {
  local file=${1:-} role=${2:-}
  [ -f "$file" ] && [[ "$role" =~ ^(student|lecturer|admin)$ ]] || die "Usage: ./manage.sh add-users <file> student|lecturer|admin"
  need_local; need_up
  mkdir -p logins; chmod 700 logins
  local base; base="logins/$(date +%Y-%m-%d_%H%M%S)-$role"
  $USERS add "$role" < "$file" > "$base.csv"
  $USERS slips "$(env_get INSTITUTION_NAME)" < "$base.csv" > "$base.html"
  chmod 600 "$base.csv" "$base.html"
  ok "$(grep -c ',created$' "$base.csv" || true) account(s) created  (role: $role)"
  echo "  Passwords: $base.csv    Printable slips: $base.html"
  grep -v ',created$' "$base.csv" | tail -n +2 | awk -F, '{print "  skipped: " $1 " (" $5 ")"}' || true
}

cmd_moodle() {
  local oh key sec; oh=$(env_get OPENCAST_HOST); key=$(env_get LTI_KEY); sec=$(env_get LTI_SECRET)
  [ -n "$key" ] && [ -n "$sec" ] || die "Set LTI_KEY and LTI_SECRET in .env, then run ./manage.sh apply"
  cat <<EOF
In Moodle (Site administration > Plugins > Activity modules > External tool > Manage tools > configure a tool manually):
  Tool name:         $(env_get INSTITUTION_NAME) Video
  Tool URL:          https://$oh/lti
  LTI version:       LTI 1.0/1.1
  Consumer key:      $key
  Shared secret:     $sec
  Default launch:    New window (or Embed)
  Privacy:           Share launcher's name: Always · Share launcher's email: Always · Accept grades: Never

Lecturers then add an "External tool" activity to their course and choose this tool. In the activity's
"Custom parameters" box put ONE of these lines:
  tool=ltitools/index.html?subtool=series&series=<SERIES-ID>     all videos of a course (series)
  tool=ltitools/index.html?subtool=upload&series=<SERIES-ID>     an upload page for the lecturer
  tool=play/<VIDEO-ID>                                            one video
The series ID is shown in Opencast's admin interface (Series > the course > Metadata) -- see docs/MOODLE.md.
Students see the videos their course is allowed to see; Moodle teachers may also record and upload.
EOF
}

cmd_home_page() {
  need_up
  if [ -f .home-page-created ]; then ok "The start page was already created ($(cat .home-page-created))."; return; fi
  for i in $(seq 1 30); do docker exec classroom-video curl -fs -o /dev/null http://localhost:3080/ 2>/dev/null && break; sleep 3; done
  local done=0
  for i in $(seq 1 12); do
    if $DC run --rm --no-deps library import-realm-tree /etc/tobira/home.yaml >/dev/null 2>&1; then done=1; break; fi
    sleep 10
  done
  [ "$done" = 1 ] || die "Could not create the start page yet. Try again in a few minutes:  ./manage.sh home-page"
  $DC run --rm --no-deps library known-groups upsert /etc/tobira/known-groups.json >/dev/null 2>&1 || true
  date +%Y-%m-%d > .home-page-created
  ok "Start page and \"Courses\" section created. Admins can edit them in the library (log in as admin)."
}

cmd_backup() {
  local media=1; [ "${1:-}" = --no-media ] && media=0
  need_up
  local d; d="backups/$(date +%Y-%m-%d_%H%M%S)"; mkdir -p "$d"; chmod 700 backups
  cp .env "$d/env"; [ -d branding ] && cp -r branding "$d/" ; [ -f .home-page-created ] && cp .home-page-created "$d/"
  docker exec classroom-video-db sh -c 'mariadb-dump -uroot -p"$MARIADB_ROOT_PASSWORD" --single-transaction opencast' | gzip > "$d/opencast-db.sql.gz"
  docker exec classroom-video-library-db pg_dump -U tobira -Fc tobira > "$d/library-db.dump"
  docker exec classroom-video-course-pages tar -czf - -C /etc/tobira . > "$d/library-config.tgz"
  if [ "$media" = 1 ]; then
    echo "  Saving videos (this can take a while)..."
    docker exec classroom-video tar -cf - -C /data opencast | cat > "$d/opencast-data.tar"
  fi
  chmod -R go-rwx "$d"
  ok "Backup saved in $d ($(du -sh "$d" | cut -f1))$([ "$media" = 0 ] && echo ' -- without videos')"
  echo "  Copy it to another machine or disk. To restore it:  ./manage.sh restore $d"
}

cmd_restore() {
  local d=${1:-}; [ -d "$d" ] && [ -f "$d/opencast-db.sql.gz" ] || die "Usage: ./manage.sh restore backups/<date>"
  local a=${CONFIRM:-}; [ -n "$a" ] || read -r -p "This REPLACES all current videos, accounts and pages with the backup. Type RESTORE: " a < /dev/tty
  [ "$a" = RESTORE ] || die "Cancelled."
  cp "$d/env" .env; chmod 600 .env; [ -d "$d/branding" ] && cp -r "$d/branding" . ; [ -f "$d/.home-page-created" ] && cp "$d/.home-page-created" .
  $DC stop opencast $LIBRARY_SERVICES >/dev/null 2>&1 || true
  $DC up -d --wait network opencast-db library-db >/dev/null 2>&1 || true
  for i in $(seq 1 30); do
    docker exec classroom-video-db sh -c 'mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" -e "select 1" opencast' >/dev/null 2>&1 \
      && docker exec classroom-video-library-db pg_isready -U tobira >/dev/null 2>&1 && break
    sleep 2
  done
  gunzip -c "$d/opencast-db.sql.gz" | docker exec -i classroom-video-db sh -c 'mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" opencast'
  docker exec -i classroom-video-library-db pg_restore -U tobira -d tobira --clean --if-exists < "$d/library-db.dump" || true
  if [ -f "$d/library-config.tgz" ]; then
    $DC run --rm -T --no-deps --entrypoint sh course-pages -c 'tar -xzf - -C /etc/tobira' < "$d/library-config.tgz"
  fi
  if [ -f "$d/opencast-data.tar" ]; then
    echo "  Restoring videos (this can take a while)..."
    $DC run --rm -T --no-deps --entrypoint sh opencast -c 'rm -rf /data/opencast && tar -xf - -C /data' < "$d/opencast-data.tar"
  fi
  $DC up -d >/dev/null 2>&1
  echo "  Waiting for Opencast to start (a few minutes)..."
  for i in $(seq 1 90); do oc_up && break; sleep 10; done
  oc_up || die "Opencast did not start. Check ./manage.sh logs, then rebuild its index in the admin interface."
  docker exec classroom-video sh -c 'curl -fs -o /dev/null -X POST -u "admin:$ORG_OPENCASTPROJECT_SECURITY_ADMIN_PASS" http://localhost:8080/index/rebuild' \
    && ok "Opencast's search index is being rebuilt from the restored data" || warn "Rebuild Opencast's index in the admin interface"
  restart_library
  ok "Restored from $d."
}

case "${1:-help}" in
  help|-h|--help) cmd_help ;;
  status) cmd_status ;;
  add-users) cmd_add_users "${2:-}" "${3:-}" ;;
  reset-password) [ -n "${2:-}" ] || die "Usage: ./manage.sh reset-password <user>"
                  [ "$2" = admin ] && die "The admin password is ADMIN_PASSWORD in .env: change it there, then ./manage.sh apply"
                  need_local; need_up; $USERS reset "$2" ;;
  remove-user) [ -n "${2:-}" ] || die "Usage: ./manage.sh remove-user <user>"; need_local; need_up; $USERS remove "$2" ;;
  list-users) need_up; $USERS list | column -t -s, ;;
  admin-password) echo "  Opencast admin: https://$(env_get OPENCAST_HOST)/admin-ui   user: admin   password: $(env_get ADMIN_PASSWORD)"
                  echo "  The same login works in the video library (Log in) for managing pages." ;;
  moodle) cmd_moodle ;;
  apply) $DC up -d >/dev/null 2>&1; restart_library; ok "Applied. Opencast restarts if its settings changed (a few minutes)." ;;
  home-page) cmd_home_page ;;
  logs) if [ "${2:-}" = all ]; then $DC logs -f --tail 100; else docker logs -f --tail 200 classroom-video; fi ;;
  backup) cmd_backup "${2:-}" ;;
  restore) cmd_restore "${2:-}" ;;
  update) $DC pull && $DC up -d && restart_library && ok "Updated. Check with: ./manage.sh status" ;;
  start) $DC up -d ;;
  stop) $DC stop ;;
  restart) $DC stop && $DC up -d ;;
  uninstall) if [ "${2:-}" = --purge ]; then a=${CONFIRM:-}; [ -n "$a" ] || read -r -p "This DELETES all videos, accounts and pages. Type DELETE: " a < /dev/tty
               [ "$a" = DELETE ] || die "Cancelled."; $DC --profile sso down -v; rm -f .home-page-created; ok "Removed, including all data."
             else $DC --profile sso down; ok "Containers removed. Videos and accounts are kept in Docker volumes (uninstall --purge deletes them)."; fi ;;
  *) cmd_help; exit 1 ;;
esac
