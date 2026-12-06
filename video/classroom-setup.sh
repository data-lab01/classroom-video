#!/bin/bash
# Classroom Video -- packaged by Robert Bakyayita
# Runs at every start, before Opencast's own setup. It rebuilds /opencast/etc from the pristine copy in the image
# and applies the settings from .env (passed in as environment variables).
set -e
log() { echo "classroom-setup: $*"; }
E=/opencast/etc

rm -rf "$E" && cp -a /opt/opencast-etc-orig "$E"

# --- Public addresses -------------------------------------------------------------------------------------------
# Opencast talks to itself on http://localhost:8080 (ORG_OPENCASTPROJECT_SERVER_URL); people use OPENCAST_URL.
: "${OPENCAST_URL:?OPENCAST_URL is not set}" "${VIDEO_URL:?VIDEO_URL is not set}"
export ORG_OPENCASTPROJECT_DOWNLOAD_URL="${OPENCAST_URL}/static"
export PROP_ORG_OPENCASTPROJECT_ADMIN_UI_URL="${OPENCAST_URL}"
export PROP_ORG_OPENCASTPROJECT_ENGAGE_UI_URL="${OPENCAST_URL}"
# Opencast reads back what it publishes through its public address. The web server (Caddy) runs in this same
# network, so point the public name at this machine (no trip out to the internet and back) ...
OC_HOSTNAME=$(printf '%s' "$OPENCAST_URL" | sed -E 's|^https?://||; s|[:/].*$||')
if ! printf '%s' "$OC_HOSTNAME" | grep -Eq '^([0-9.]+|localhost)$'; then
  grep -q " ${OC_HOSTNAME}\$" /etc/hosts 2>/dev/null || echo "127.0.0.1 ${OC_HOSTNAME}" >> /etc/hosts
fi
# ... and trust the web server's own certificate authority, used for IP addresses and test installs
# (Opencast's start-up copies everything in /usr/local/share/ca-certificates into Java's trust store).
if [ -d /caddy-data ]; then
  for i in $(seq 1 30); do [ -s /caddy-data/caddy/pki/authorities/local/root.crt ] && break; sleep 2; done
  if [ -s /caddy-data/caddy/pki/authorities/local/root.crt ]; then
    cp /caddy-data/caddy/pki/authorities/local/root.crt /usr/local/share/ca-certificates/classroom-video-caddy.crt && chmod 644 /usr/local/share/ca-certificates/classroom-video-caddy.crt
  fi
fi

# --- Institution name -------------------------------------------------------------------------------------------
ORG="$E/org.opencastproject.organization-mh_default_org.cfg"
sed -i "s|^name=.*|name=${INSTITUTION_NAME:-Classroom Video}|" "$ORG"
# "Media module" links in the admin interface go to the video library (Tobira)
sed -i "s|^prop.org.opencastproject.admin.mediamodule.url=.*|prop.org.opencastproject.admin.mediamodule.url=${VIDEO_URL}|" "$ORG"
cat >> "$ORG" <<EOF
prop.org.opencastproject.admin.help.documentation.url=https://github.com/data-lab01/classroom-video/tree/main/docs
EOF

. /opt/classroom/protect-files.sh
if protect_files; then
  log "video files: protected by sign-in"
else
  log "video files: open by their (unguessable) address, as VIDEO_HOST has no trusted certificate"
  echo "authentication.required = false" >> "$E/org.opencastproject.fsresources.StaticResourceServlet.cfg"
fi

# --- Video library (Tobira) signs people in to Studio, the editor and protected videos with short-lived tokens ---
SEC="$E/security/mh_default_org.xml"
sed -i 's|<!-- <property name="jwksUrl" value="https://replace-me.invalid/.well-known/jwks.json" /> -->|<property name="jwksUrl" value="http://localhost:3080/.well-known/jwks.json" />|' "$SEC"
grep -q 'name="jwksUrl" value="http://localhost:3080' "$SEC" || { log "ERROR: could not enable the video library sign-in"; exit 1; }
# The library's tokens for video files name no person, only "may read video X". Each video gets its own
# viewer account (library-e:<id>), so parallel requests for different videos never update the same database rows
# (a shared account deadlocked and refused some thumbnails) and one video's access never mixes with another's.
sed -i "s|<property name=\"usernameMapping\" value=\"\['sub'\]\" />|<property name=\"usernameMapping\" value=\"['sub'] ?: 'library-' + ['oc']?.toString()?.replaceAll('[^a-zA-Z0-9:-]', '')\" />|" "$SEC"
sed -i "s|<value>'ROLE_JWT_USER'</value>|<value>['sub'] != null ? 'ROLE_JWT_USER' : null</value>|; s|<value>'ROLE_JWT_USER_' + \['sub'\]</value>|<value>['sub'] != null ? 'ROLE_JWT_USER_' + ['sub'] : null</value>|" "$SEC"
grep -q "'library-' + \['oc'\]?" "$SEC" || { log "ERROR: could not set the video-file sign-in"; exit 1; }
sed -i "s|<property name=\"nameMapping\" value=\"\['name'\]\" />|<property name=\"nameMapping\" value=\"['name'] ?: 'Video library viewer'\" />|" "$SEC"
grep -q "Video library viewer" "$SEC" || { log "ERROR: could not adjust the video library sign-in"; exit 1; }
# After logging in on Opencast's own page: admins to the admin interface, lecturers to Studio, everyone else to
# the video library (instead of Opencast's old basic media page)
sed -i "s|<entry key=\"\*\" value=\"/engage/ui/index.html\" />|<entry key=\"ROLE_LECTURER\" value=\"/studio/index.html\" /><entry key=\"*\" value=\"${VIDEO_URL}/\" />|" "$SEC"
# Opencast's admin interface: link each series to its page in the video library
cat >> "$E/org.opencastproject.adminui.endpoint.SeriesEndpoint.cfg" <<EOF
tobira.mh_default_org.origin=${VIDEO_URL}
EOF

# --- Moodle and other LMSs (LTI 1.1) ---------------------------------------------------------------------------
if [ -n "${LTI_KEY:-}" ] && [ -n "${LTI_SECRET:-}" ]; then
  sed -i 's|<!-- ref bean="lti11AuthenticationFilter" /> -->|<ref bean="lti11AuthenticationFilter" />|' "$SEC"
  cat >> "$E/org.opencastproject.kernel.security.OAuthConsumerDetailsService.cfg" <<EOF
oauth.consumer.name.1=${LTI_NAME:-Moodle}
oauth.consumer.key.1=${LTI_KEY}
oauth.consumer.secret.1=${LTI_SECRET}
EOF
  # Teachers in Moodle can upload and record into their course's series; students only watch
  cat >> "$E/org.opencastproject.security.lti.LtiLaunchAuthenticationHandlerImpl.cfg" <<EOF
lti.create_jpa_user_reference=true
lti.create_jpa_user_reference.roles=instructor
lti.custom_role_name.1=Instructor
lti.custom_roles.1=ROLE_STUDIO,ROLE_UI_EVENTS_EDITOR_VIEW,ROLE_UI_EVENTS_EDITOR_EDIT,ROLE_LECTURER
EOF
  log "Moodle/LTI enabled (consumer key: ${LTI_KEY})"
else
  log "Moodle/LTI not enabled (set LTI_KEY and LTI_SECRET in .env)"
fi

# --- Optional email (processing failure notices) --------------------------------------------------------------
if [ -n "${SMTP_HOST:-}" ]; then
  cat >> "$E/org.opencastproject.kernel.mail.SmtpService.cfg" <<EOF
mail.transport.protocol=smtp
mail.smtp.host=${SMTP_HOST}
mail.smtp.port=${SMTP_PORT:-587}
mail.smtp.starttls.enable=true
mail.smtp.auth=true
mail.user=${SMTP_USER:-}
mail.password=${SMTP_PASS:-}
mail.from=${SMTP_FROM:-}
EOF
fi

log "settings applied for ${INSTITUTION_NAME:-?} (${OPENCAST_URL}, library ${VIDEO_URL})"
