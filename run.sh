#!/bin/sh
set -e
files="-f docker-compose.yml"
for server in "$@"; do
  [ -f "docker-compose.$server.yml" ] || { echo "Unknown server: $server (hapi, aidbox, wso2, microsoft, spark, blaze, medplum, icanbwell, hfs, linuxforhealth)" >&2; exit 1; }
  files="$files -f docker-compose.$server.yml"
done
docker compose $files build
docker compose $files up
