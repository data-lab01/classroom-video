# Changelog

## 1.0.1 -- 2026-12
- Thumbnails and videos no longer fail to load on servers reached by an IP address or `localhost`. Browsers refuse
  the library's sign-in helper for video files without a trusted certificate. New setting
  `VIDEO_FILE_PROTECTION=auto` keeps files protected on a domain name, and opens them by their long random address
  on an IP address (pages, search and "who may watch" still apply). See the admin guide.

## 1.0.0 -- 2026-12
First release.
- **Opencast 21.1**: lecture capture and processing, Opencast Studio (record screen and camera in the browser),
  the video editor, and the admin interface
- **Video library (Tobira 4.3)**: course pages, search, the Paella player, upload and "My videos" for lecturers,
  with the institution's name, logo and colour
- Every series (course) gets its own page under **Courses** automatically
- **Accounts**: `./manage.sh add-users` with printable login slips, or university single sign-on through
  Classroom Identity (lecturer/staff and video-admin roles); a branded Opencast login page
- **Moodle** (LTI 1.1): course videos, upload and single videos inside Moodle courses
- HTTPS through Caddy (Let's Encrypt, or a local certificate for IP addresses)
- `install.sh` (interactive or `--yes`), `manage.sh` (accounts, backups, restore, updates, status)
- Images for linux/amd64 and linux/arm64
