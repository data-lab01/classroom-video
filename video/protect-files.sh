# Classroom Video -- packaged by Robert Bakyayita
# Are video files protected by sign-in tokens? Browsers only allow the library's token helper on a site with a
# trusted certificate, i.e. a domain name. VIDEO_FILE_PROTECTION=auto (default): on for a domain name, off for an
# IP address or localhost. When off, pages, search and "who may watch" still apply, and a file opens only from
# its long random address.
protect_files() {
  case "${VIDEO_FILE_PROTECTION:-auto}" in
    on|yes|true) return 0 ;;
    off|no|false) return 1 ;;
  esac
  local h=${VIDEO_URL#https://}; h=${h%%[:/]*}
  case "$h" in
    localhost|*.localhost) return 1 ;;
    *[!0-9.]*) return 0 ;;     # contains a letter: a domain name
    *) return 1 ;;             # only digits and dots: an IP address
  esac
}
