#!/usr/bin/env bash
# Ejecuta el TP final dentro de la imagen de la cátedra (curso-sc:amd64 o curso-sc:arm64).
#
# Uso:
#   ./run-podman.sh          # abre una shell interactiva en /curso
#   ./run-podman.sh test     # corre forge test (E2) y aiken check (C5)
#   ./run-podman.sh demo     # corre ethereum/demo.sh y cardano/demo.sh
#   ./run-podman.sh <cmd..>  # corre un comando arbitrario dentro de /curso
#
# Variable opcional:
#   IMAGE=curso-sc:amd64 ./run-podman.sh test

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"

if command -v podman >/dev/null 2>&1; then
    ENGINE=podman
elif [ -x /opt/podman/bin/podman ]; then
    ENGINE=/opt/podman/bin/podman
elif command -v docker >/dev/null 2>&1; then
    ENGINE=docker
else
    echo "ERROR: no encontré podman ni docker en el PATH." >&2
    exit 1
fi

if [ -z "${IMAGE:-}" ]; then
    case "$(uname -m)" in
        x86_64|amd64)  ARCH=amd64 ;;
        arm64|aarch64) ARCH=arm64 ;;
        *) echo "ERROR: arquitectura no soportada: $(uname -m)" >&2; exit 1 ;;
    esac
    IMAGE="curso-sc:${ARCH}"
fi

if ! "$ENGINE" image exists "$IMAGE" >/dev/null 2>&1 && ! "$ENGINE" image inspect "$IMAGE" >/dev/null 2>&1; then
    echo "ERROR: no existe la imagen local '${IMAGE}'." >&2
    echo "Construila desde curso-smartcontracts-publico con:" >&2
    echo "  ./scripts/build-image.sh ${ARCH:-amd64}" >&2
    echo "o cargala con: ${ENGINE} load -i <archivo.tar>" >&2
    exit 1
fi

MOUNT_OPT=""
if [ "$(uname -s)" = "Linux" ]; then
    MOUNT_OPT=":z"
fi

TTY_FLAGS=()
if [ -t 0 ]; then
    TTY_FLAGS+=(-i)
fi
if [ -t 1 ]; then
    TTY_FLAGS+=(-t)
fi

run_in_container() {
    "$ENGINE" run --rm ${TTY_FLAGS[@]+"${TTY_FLAGS[@]}"} \
        -u root \
        -v "${ROOT_DIR}:/curso${MOUNT_OPT}" \
        -w /curso \
        "$IMAGE" \
        "$@"
}

case "${1:-}" in
    "")
        run_in_container /bin/bash
        ;;
    test)
        run_in_container bash -lc '
            set -euo pipefail
            echo "=== Ethereum (E2): forge test ==="
            cd /curso/ethereum && forge test
            echo
            echo "=== Cardano (C5): aiken check ==="
            cd /curso/cardano && aiken check
        '
        ;;
    demo)
        run_in_container bash -lc '
            set -euo pipefail
            echo "=== Demo Ethereum (E2) ==="
            /curso/ethereum/demo.sh
            echo
            echo "=== Demo Cardano (C5) ==="
            /curso/cardano/demo.sh
        '
        ;;
    *)
        run_in_container "$@"
        ;;
esac
