# Classroom Video -- search engine for Opencast (OpenSearch 3 with the analysis-icu plugin Opencast requires)
FROM opensearchproject/opensearch:3.10.1
LABEL org.opencontainers.image.title="Classroom Video search" \
      org.opencontainers.image.source="https://github.com/data-lab01/classroom-video" \
      org.opencontainers.image.licenses="Apache-2.0"
RUN bin/opensearch-plugin install --batch analysis-icu
