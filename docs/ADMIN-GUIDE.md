# Administrator guide

*Classroom Video -- packaged by Robert Bakyayita*

All commands run in the install folder (`/opt/classroom-video`) as root: `sudo ./manage.sh <command>`.
`./manage.sh help` lists them all.

## The two addresses
| Address | What it is | Who uses it |
|---|---|---|
| `https://VIDEO_HOST` | The **video library** (Tobira): courses, search, the player, upload, "My videos" | everyone |
| `https://OPENCAST_HOST` (default `VIDEO_HOST:8443`) | **Opencast**: recording studio, video editor, video files, the admin interface | opened from the library automatically; admins go there directly |

If port 8443 is blocked on your network, give Opencast its own name instead (`OPENCAST_HOST=opencast.umu.ac.ug`,
with a DNS record for it) and run `./manage.sh apply`.

## Accounts
**Local accounts** (`AUTH_MODE=local`, the default). Make a text file, one person per line: `ID[,Full name[,email]]`
```
# BSc Statistics year 2
2024-b021-10123,Achieng Mary
2024-b021-10124,Ssemakula John,jssemakula@umu.ac.ug
```
```bash
sudo ./manage.sh add-users students.txt student      # or lecturer, or admin
sudo ./manage.sh list-users
sudo ./manage.sh reset-password 2024-b021-10123
sudo ./manage.sh remove-user 2024-b021-10123         # their videos stay
```
`add-users` saves the passwords in `logins/<date>-<role>.csv` and **printable login slips** in
`logins/<date>-<role>.html` (open in a browser, print, cut). People who already have an account are skipped.
Without an email column, `EMAIL_DOMAIN` from `.env` is used (`2024-b021-10123@umu.ac.ug`).

| Role | Can do |
|---|---|
| student | watch, search, download, bookmark, make playlists |
| lecturer | also upload, record (Studio), cut videos, create course series, set who may watch |
| admin | also edit the library's pages and use Opencast's admin interface |

**University single sign-on**: see [SINGLE-SIGN-ON.md](SINGLE-SIGN-ON.md). **Moodle**: see [MOODLE.md](MOODLE.md).

**The `admin` account** always works (`./manage.sh admin-password` shows it). Use it in Opencast's admin
interface (*Organization > Users*) to edit any account by hand, and in the library to edit pages.

## The library's pages
- The start page and the **Courses** section are created by the installer.
- Every series (course) gets its own page under Courses automatically, about a minute after it is created
  (`COURSE_PAGES=auto`; set `off` to arrange pages yourself).
- Log in to the library as `admin` (or a video admin) to change any page: *Edit page* at the bottom of the page
  lets you add text, videos, a series or a playlist, and sub-pages (for faculties or departments). Lecturers may
  edit the pages under Courses.

## Domain name or IP address?
Use a **domain name** for real use. With one, the server gets a trusted certificate and video files can only be
fetched by people allowed to watch them. With an **IP address** the certificate is self-made: everyone sees a
warning once, and browsers won't run the library's sign-in helper for video files. So with an IP address
(`VIDEO_FILE_PROTECTION=auto`) files open by their long random address instead. Pages, search, course lists and
"who may watch" still apply, but someone who copies a file's address can pass it on.

## Look and feel
- Logo: put `logo.svg` or `logo.png` in `branding/`, then `./manage.sh apply`.
- `INSTITUTION_NAME` and `THEME_COLOR` in `.env`, then `./manage.sh apply`.

## Processing and the admin interface
Opencast's admin interface (`https://OPENCAST_HOST/admin-ui`, log in as `admin`) shows every video, its
processing state (*Events*), series, users, and the servers' health (*Systems*). A video stuck at "Processing" or
"Failed": open it > *Workflows* to see the failing step; *Actions > Start task > Publish* runs it again.
Processing takes roughly as long as the video's length, more with many uploads at once. More CPU cores help most.

## Backups
```bash
sudo ./manage.sh backup               # databases, settings, pages AND all videos  -> backups/<date>/
sudo ./manage.sh backup --no-media    # without the videos (small; good for a nightly copy)
sudo ./manage.sh restore backups/<date>
```
Copy `backups/` to another machine or disk. Nightly at 02:00 (crontab -e as root):
`0 2 * * * cd /opt/classroom-video && ./manage.sh backup --no-media >/dev/null && find backups -maxdepth 1 -mtime +14 -exec rm -rf {} +`

## Updates, logs and storage
- `./manage.sh update` downloads newer images of the same version line and restarts.
- `./manage.sh status` shows the services, addresses and disk use. `./manage.sh logs` follows Opencast's log;
  `./manage.sh logs all` every service.
- Videos live in the Docker volume `classroom-video_opencast-data` (one hour of lecture is about 1-2 GB after
  processing). To put them on a bigger disk, move Docker's data folder (`data-root` in `/etc/docker/daemon.json`).

## Hardware
| Size | CPU | Memory | Disk |
|---|---|---|---|
| A department, a few uploads a day | 4 cores | 8 GB | 200 GB |
| A faculty or small university | 8 cores | 16 GB | 1 TB+ |
Processing (transcoding) uses all CPU cores; watching uses little. Opencast also runs on ARM servers.

## Troubleshooting
| Problem | Fix |
|---|---|
| Library works, but upload or record says it can't reach the server | Port 8443 (or the `OPENCAST_HOST` name) is blocked or has no DNS record |
| "Failed to load thumbnail" with an IP address | Run `./manage.sh apply` (older settings); see *Domain name or IP address?* |
| Certificate warning | Normal with an IP address; with a domain, check its DNS points here and ports 80/443 are open |
| A new video does not appear | It is still processing (Opencast admin > Events); course pages appear about a minute after the series is created |
| A student can't see a course | Check the series' access policy includes *Students* or *Logged in users* |
| After editing `.env` nothing changed | Run `./manage.sh apply` |
