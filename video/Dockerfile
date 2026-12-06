# Classroom Video -- packaged by Robert Bakyayita
# Opencast 21 (all-in-one) with the classroom settings, the Tobira helpers and the deployment kit.
FROM quay.io/opencast/allinone:21.1

LABEL org.opencontainers.image.title="Classroom Video" \
      org.opencontainers.image.description="Lecture capture and video library for universities: Opencast 21 + Tobira, packaged by Robert Bakyayita" \
      org.opencontainers.image.source="https://github.com/data-lab01/classroom-video" \
      org.opencontainers.image.licenses="MIT AND ECL-2.0" \
      org.opencontainers.image.version="1.0.1"

# python3 runs the small sign-in helper (single sign-on mode) and the account tools
RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends python3 \
 && rm -rf /var/lib/apt/lists/*

# Keep a pristine copy of Opencast's settings: classroom-setup.sh rebuilds /opencast/etc from it at every start,
# so a changed .env always takes effect and nothing stale is left behind.
RUN cp -a /opencast/etc /opt/opencast-etc-orig

COPY classroom-setup.sh protect-files.sh entrypoint.sh get-kit render-tobira tobira-auth.py course-pages.py classroom-users LICENSE /opt/classroom/
COPY kit /opt/classroom/kit
RUN chmod 755 /opt/classroom/*.sh /opt/classroom/get-kit /opt/classroom/render-tobira /opt/classroom/classroom-users \
 && ln -s /opt/classroom/get-kit /usr/local/bin/get-kit

ENTRYPOINT ["/opt/classroom/entrypoint.sh"]
CMD ["app:start"]
