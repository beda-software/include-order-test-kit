#!/bin/sh
# Pull images, build Inferno and migrate its database.
# Name the FHIR servers to pull too: hapi, aidbox, wso2, microsoft, spark, blaze, medplum, icanbwell, hfs, linuxforhealth.
#
#   ./setup.sh hapi wso2
set -e
files="-f docker-compose.yml"
for server in "$@"; do
  [ -f "docker-compose.$server.yml" ] || { echo "Unknown server: $server (hapi, aidbox, wso2, microsoft, spark, blaze, medplum, icanbwell, hfs, linuxforhealth)" >&2; exit 1; }
  files="$files -f docker-compose.$server.yml"
done
docker compose $files pull
docker compose $files build
docker compose $files run --rm inferno bundle exec inferno migrate
