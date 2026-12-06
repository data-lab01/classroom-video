#!/bin/bash
# Classroom Video -- packaged by Robert Bakyayita
set -e
case "${1:-app:start}" in
  get-kit)       exec /opt/classroom/get-kit ;;
  render-tobira) exec /opt/classroom/render-tobira ;;
  tobira-auth)   exec python3 /opt/classroom/tobira-auth.py ;;
  course-pages)  exec python3 /opt/classroom/course-pages.py ;;
  app:start)     . /opt/classroom/classroom-setup.sh; exec /docker-entrypoint.sh app:start ;;
  *)             exec /docker-entrypoint.sh "$@" ;;
esac
