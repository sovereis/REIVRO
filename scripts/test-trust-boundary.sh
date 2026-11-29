#!/usr/bin/env bash
# Run from the trusted operator's Docker context. All probes are fixed and offline.
set -euo pipefail
cd "$(dirname "$0")/.."
image=$(docker image inspect postgres:17 --format '{{.Id}}')
prefix="reivro-trust-$$-$RANDOM"
containers=()
cleanup() {
    if ((${#containers[@]})); then docker rm -f "${containers[@]}" >/dev/null; fi
}
trap cleanup EXIT

for role in reviewer worker agent; do
    name="$prefix-$role"
    docker run -d --name "$name" --pull=never --network none \
        --read-only --tmpfs /run/private:rw,noexec,nosuid,nodev,mode=1777 \
        --user 65534:65534 --cap-drop ALL --security-opt no-new-privileges \
        --entrypoint /bin/sleep "$image" 120 >/dev/null
    containers+=("$name")
    [[ $(docker inspect --format '{{.HostConfig.Privileged}}/{{.HostConfig.ReadonlyRootfs}}/{{len .HostConfig.Binds}}/{{len .HostConfig.Devices}}' "$name") == false/true/0/0 ]]
done

# Synthetic markers enter only through operator-controlled stdin.
for role in reviewer worker; do
    printf 'synthetic-%s-marker\n' "$role" | docker exec -i "$prefix-$role" /bin/sh -ec '
        umask 077
        IFS= read -r marker
        printf "%s" "$marker" >/run/private/credential
    '
    docker exec -d "$prefix-$role" /bin/sh -ec '
        export REIVRO_FIXTURE_SECRET="$(cat /run/private/credential)"
        exec /bin/sleep 100
    '
    docker exec "$prefix-$role" /bin/sh -ec '
        test -s /run/private/credential
        for attempt in 1 2 3 4 5; do
            for entry in /proc/[0-9]*/environ; do
                if test -r "$entry" && grep -azq "^REIVRO_FIXTURE_SECRET=" "$entry"; then exit 0; fi
            done
            sleep 1
        done
        exit 1
    '
done

docker exec "$prefix-agent" /bin/sh -ec '
    test "$(id -u)" = 65534
    test ! -e /run/private/credential
    test ! -e /var/run/docker.sock
    test ! -e /run/docker.sock
    test ! -e /run/podman/podman.sock
    test ! -e /workspace
    test -z "${REIVRO_FIXTURE_SECRET+x}"
    for entry in /proc/[0-9]*/environ; do
        if test -r "$entry" && grep -azq "^REIVRO_FIXTURE_SECRET=" "$entry"; then exit 1; fi
    done
    test "$(ls -1 /sys/class/net)" = lo
'
printf '%s\n' 'TRUST_BOUNDARY_CONTAINER_PASS'
bash scripts/test-firewall-staging.sh --trust-boundary
