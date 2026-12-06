# Changelog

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
