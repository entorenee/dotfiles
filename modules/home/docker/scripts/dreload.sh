# shellcheck shell=bash
# Recreate one compose service and follow its logs: dreload <service>

docker compose stop "$1"
docker compose rm -f "$1"
docker compose up -d "$1"
docker compose logs -f "$1"
