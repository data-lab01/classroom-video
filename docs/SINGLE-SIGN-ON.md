# University single sign-on (Classroom Identity)

*Classroom Video -- packaged by Robert Bakyayita*

With single sign-on, students and staff log in to the video library with their **university account**
(from [Classroom Identity](https://github.com/data-lab01/classroom-identity), which can itself use Microsoft 365,
Google Workspace or LDAP/Active Directory). Nobody needs a separate video password and there are no login slips.

## What people can do
Roles come from Classroom Identity:

| Role in Classroom Identity | In the video library |
|---|---|
| `student` (or any other role) | Watch, search, bookmark and make playlists |
| `lecturer` or `staff` | Also upload, record with Opencast Studio, edit videos, create course series |
| `video-admin` | Also administer the library and Opencast |

The role lists are `SSO_LECTURER_ROLES` and `SSO_ADMIN_ROLES` in `.env`. To make someone a video administrator,
give them the `video-admin` role in Classroom Identity's admin console (Realm *university* > Users > the person >
Role mapping > Assign role; create the role first under Realm roles if it does not exist).

## Set it up (10 minutes)
1. **On the identity server**, register the video library (use your library's address):
   ```bash
   sudo ./manage.sh app-add video https://video.umu.ac.ug/oauth2/callback
   ```
   It prints `issuer=...`, `client_id=video` and `client_secret=...`.
2. **On the video server**, edit `/opt/classroom-video/.env`:
   ```
   AUTH_MODE=sso
   COMPOSE_PROFILES=sso
   SSO_ISSUER_URL=https://login.umu.ac.ug/realms/university
   SSO_CLIENT_ID=video
   SSO_CLIENT_SECRET=<the printed secret>
   SSO_LABEL=Uganda Martyrs University, Nkozi login
   ```
3. Apply:
   ```bash
   sudo ./manage.sh apply
   ```
4. Open the library and click **Log in**: you are sent to the university login page and come back logged in.

## Good to know
- The **`admin`** account (password in `.env`) keeps working for Opencast's admin interface
  (`https://<OPENCAST_HOST>/admin-ui`), so you can never lock yourself out.
- Accounts made earlier with `./manage.sh add-users` are not used while `AUTH_MODE=sso`; videos they uploaded stay.
  Give those people the same username in Classroom Identity and they keep their videos.
- Recording (Studio) and the editor open already logged in from the library: nobody types a second password.
- Logging out of the library ends the library session; the university login stays signed in until the browser closes
  or the person logs out at the identity server.
- Switching back: set `AUTH_MODE=local`, remove `sso` from `COMPOSE_PROFILES`, `./manage.sh apply`.

## Troubleshooting
| What you see | Fix |
|---|---|
| "Invalid parameter: redirect_uri" on the university login page | The address given to `app-add` must be exactly `https://<VIDEO_HOST>/oauth2/callback` |
| Login goes round in a circle | Check `./manage.sh logs all` for `classroom-video-sso`; the client secret or issuer is wrong |
| A lecturer can't upload | They need the `lecturer` or `staff` role in Classroom Identity; they log out and in again |
| Test servers with self-made certificates | `SSO_SKIP_TLS_VERIFY=true` in `.env` (never on a real server) |
