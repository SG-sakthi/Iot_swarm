#!/usr/bin/env bash
set -euo pipefail

project_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
docker_bin=${DOCKER_CLI:-$(command -v docker 2>/dev/null || true)}

if [[ -z "$docker_bin" && -x /usr/bin/docker ]]; then
    docker_bin=/usr/bin/docker
fi

if [[ -z "$docker_bin" || ! -x "$docker_bin" ]]; then
    printf 'Docker executable not found. Set DOCKER_CLI or install Docker.\n' >&2
    exit 1
fi

if [[ -z "${DISPLAY:-}" || "$DISPLAY" != :* ]]; then
    printf 'A local X11 display is required (DISPLAY should look like :0).\n' >&2
    exit 1
fi

if (( $# > 1 )); then
    printf 'Usage: %s [simulation.nam]\n' "$0" >&2
    exit 2
fi

nam_file=${1:-stage5_energy_resilience.nam}
if [[ "$nam_file" == */* ]]; then
    printf 'Pass only a NAM filename stored in simulations/: %s\n' "$nam_file" >&2
    exit 1
fi

if [[ -f "$project_root/simulations/$nam_file" ]]; then
    cd "$project_root"
    exec "$docker_bin" compose run --rm \
        --user "$(/usr/bin/id -u):$(/usr/bin/id -g)" \
        -e DISPLAY="$DISPLAY" \
        -e HOME=/tmp \
        -v /tmp/.X11-unix:/tmp/.X11-unix:ro \
        ns2 \
        /opt/ns-allinone-2.35/nam-1.15/nam "/home/simulations/$nam_file"
fi

if [[ "$nam_file" != stage5_energy_resilience.nam ]]; then
    printf 'NAM trace not found in simulations/: %s\n' "$nam_file" >&2
    exit 1
fi

cd "$project_root"
exec "$docker_bin" compose run --rm \
    --user "$(/usr/bin/id -u):$(/usr/bin/id -g)" \
    -e DISPLAY="$DISPLAY" \
    -e HOME=/tmp \
    -v /tmp/.X11-unix:/tmp/.X11-unix:ro \
    ns2 \
    bash -lc '
        set -e
        source /home/scripts/env.sh >/dev/null
        mkdir -p /tmp/stage5_animation
        cd /tmp/stage5_animation
        ns /home/stage5_energy_resilience.tcl
        exec nam /tmp/stage5_animation/stage5_energy_resilience.nam
    '