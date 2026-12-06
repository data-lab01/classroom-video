# Classroom Video

*Packaged by **Robert Bakyayita** · MIT License (kit) · Opencast and Tobira are under their own open-source licences
(ECL-2.0 and Apache-2.0)*

Ready-to-run, self-hosted **lecture capture and video library** for universities. Lecturers record or upload their
lectures, and students watch them by course, search or Moodle, all on your own server.

![The video library](docs/screenshots/1-home.png)

**Features**
- **Opencast 21.1**: processes every video for phones, laptops and slow connections, and includes
  **Opencast Studio** (record screen and camera in the browser, nothing to install), a video editor for cutting,
  and a full admin interface
- A modern **video library** (Tobira 4.3) with your institution's name, logo and colour: course pages, search
  (inside titles and descriptions), the Paella player with speed control, downloads, bookmarks and playlists
- **Every course gets its own page automatically**: lecturers create a series, and it appears under *Courses*
- **Accounts your way**: bulk accounts with **printable login slips**, or **university single sign-on** through
  [Classroom Identity](https://github.com/data-lab01/classroom-identity), or straight from **Moodle** (LTI)
- **HTTPS** through Caddy, using a free Let's Encrypt certificate
- One-command installer, backups and restore, and runs on both x86_64 and ARM servers

The example settings are for **Uganda Martyrs University, Nkozi**.

Docker image: [`wamarobert/classroom-video`](https://hub.docker.com/r/wamarobert/classroom-video) (linux/amd64, linux/arm64)

---

## What you need
- A Linux server (Ubuntu 22.04 or 24.04 recommended) with Docker. The installer can install Docker for you.
- **4 CPU cores and 8 GB of RAM** for a department (8 cores and 16 GB for a faculty), and room for the videos:
  one hour of lecture takes about 1-2 GB, so plan **200 GB or more**
- Ports **80**, **443** and **8443** open
- *(Recommended)* a domain name pointing at the server, such as `video.umu.ac.ug`

## Install (for system administrators)

Everything comes from Docker Hub. Two commands:

```bash
# 1. Get the deployment kit out of the image
sudo docker run --rm -v /opt/classroom-video:/kit wamarobert/classroom-video:1.0.0 get-kit

# 2. Run the installer (it asks for the institution name and web address)
sudo bash /opt/classroom-video/install.sh
```

The installer checks the server, generates all the passwords, starts the services, creates the library's start
page and prints the **admin** login. The first start takes 3-5 minutes.

**Unattended install:**
```bash
sudo bash /opt/classroom-video/install.sh --yes \
  --name "Uganda Martyrs University, Nkozi" --host video.umu.ac.ug --admin-email it-admin@umu.ac.ug
```

<details>
<summary>Alternative: install from GitHub, or configure by hand</summary>

```bash
sudo git clone https://github.com/data-lab01/classroom-video.git /opt/classroom-video
sudo bash /opt/classroom-video/install.sh
```
Or without the installer: `cp .env.example .env`, edit the lines marked `<-- EDIT`, fill in every password line
(`openssl rand -hex 16`), then `sudo docker compose up -d` and `sudo ./manage.sh home-page`.
</details>

## Two addresses
| Address | What it is |
|---|---|
| `https://video.umu.ac.ug` | The **video library**: what students and lecturers open |
| `https://video.umu.ac.ug:8443` | **Opencast**: the recording studio, editor and admin interface (opened from the library automatically) |

If port 8443 is blocked, give Opencast its own name instead (for example `opencast.umu.ac.ug`).

## Accounts
```bash
sudo ./manage.sh add-users lecturers.txt lecturer    # one "ID,Full name" per line
sudo ./manage.sh add-users students.txt student      # passwords + printable login slips in logins/
sudo ./manage.sh reset-password 2024-b021-10123
```
| Role | Can do |
|---|---|
| student | watch, search, download, bookmark, make playlists |
| lecturer | also upload, record in the browser, cut videos, create course series, choose who may watch |
| admin | also edit the library's pages and use Opencast's admin interface |

Or let everyone use their university login: [docs/SINGLE-SIGN-ON.md](docs/SINGLE-SIGN-ON.md).
Moodle courses can show their videos too: [docs/MOODLE.md](docs/MOODLE.md).

## Screenshots
| | |
|---|---|
| ![Courses](docs/screenshots/3-courses.png) Every course has its own page | ![A course](docs/screenshots/4-course.png) A course's lectures |
| ![Player](docs/screenshots/5-player.png) The player | ![Search](docs/screenshots/6-search.png) Search |
| ![My videos](docs/screenshots/8-my-videos.png) A lecturer's videos | ![Upload](docs/screenshots/9-upload.png) Upload |
| ![Login slips](docs/screenshots/slips.png) Printable login slips | ![Opencast admin](docs/screenshots/11-opencast-admin.png) Opencast's admin interface |

## Guides
- [Administrator guide](docs/ADMIN-GUIDE.md): accounts, pages, look, backups, updates, troubleshooting
- [Lecturer guide](docs/LECTURER-GUIDE.md): course series, upload, record with Studio, cut, share
- [Student guide](docs/STUDENT-GUIDE.md)
- [Single sign-on](docs/SINGLE-SIGN-ON.md) · [Moodle](docs/MOODLE.md) · [Your logo](branding/README.md)

## Management
```
./manage.sh status            what is running, addresses, disk use
./manage.sh add-users ...     accounts and login slips (also reset-password, remove-user, list-users)
./manage.sh moodle            what to enter in Moodle
./manage.sh apply             apply changes made in .env or branding/
./manage.sh backup            save everything (--no-media: without the videos)
./manage.sh restore <folder>  restore a backup
./manage.sh update            newer images
```

## What is inside
| Service | Image |
|---|---|
| Opencast 21.1 (all-in-one) with the Classroom setup | `wamarobert/classroom-video:1.0.0` |
| OpenSearch 3 with the ICU plugin (Opencast's index) | `wamarobert/classroom-video:1.0.0-search` |
| Tobira 4.3 video library, with PostgreSQL 17 and Meilisearch | `ghcr.io/elan-ev/tobira`, `postgres`, `getmeili/meilisearch` |
| MariaDB 11.4 (Opencast's database) | `mariadb` |
| Caddy 2 (HTTPS) | `caddy` |
| oauth2-proxy + Redis (only for single sign-on) | `quay.io/oauth2-proxy/oauth2-proxy`, `redis` |

## Licence
The kit (scripts, settings and documents) is MIT licensed, see [LICENSE](LICENSE). Opencast is under the
Educational Community License 2.0 and Tobira under the Apache License 2.0; their images are used unchanged
except for the Classroom setup scripts added on top of Opencast.
