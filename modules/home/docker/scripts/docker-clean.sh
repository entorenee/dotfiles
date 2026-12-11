# shellcheck shell=bash
# Remove every container, image, volume, and network.

docker ps -aq | xargs -r docker rm -f -v

docker images -q | xargs -r docker rmi -f

docker volume ls -q | xargs -r docker volume rm

# prune, not `network ls | network rm`: the predefined bridge/host/none networks
# cannot be removed, and prune skips them.
docker network prune -f
