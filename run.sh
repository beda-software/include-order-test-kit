#!/bin/sh
# Build and start Inferno with the FHIR servers you name: hapi, aidbox, wso2, microsoft, spark.
#
#   ./run.sh hapi wso2
set -e
files="-f docker-compose.yml"
for server in "$@"; do
  [ -f "docker-compose.$server.yml" ] || { echo "Unknown server: $server (hapi, aidbox, wso2, microsoft, spark)" >&2; exit 1; }
  files="$files -f docker-compose.$server.yml"
done
docker compose $files build
docker compose $files up
