# TP final - "Explicá una vulnerabilidad"

- **Ethereum:** E2 · `delegatecall` y colisión de storage en proxies → `ethereum/`
- **Cardano:** C5 · Unbounded inputs (fragmentación del estado) → `cardano/`

## Cómo correr con el Podman de la cátedra (`curso-sc`)

Usa la imagen `curso-sc:amd64` (Intel/AMD) o `curso-sc:arm64` (Apple Silicon) construida o cargada desde `curso-smartcontracts-publico`.

Con el script incluido (detecta arquitectura y monta esta carpeta en `/curso`):

```bash
./run-podman.sh test     # corre forge test (8 tests) + aiken check (34 tests)
./run-podman.sh demo     # corre ethereum/demo.sh + cardano/demo.sh
./run-podman.sh          # abre una shell interactiva en /curso
```

O directamente con `podman` (como indica el `README.md` de la cátedra):

```bash
podman run -it --rm -u root -v "$PWD":/curso:z curso-sc:amd64
# (en Apple Silicon: curso-sc:arm64 y sin :z)
```

Y una vez adentro de `/curso`:

```bash
cd /curso/ethereum && forge test && ./demo.sh     # 8 tests + Slither
cd /curso/cardano  && aiken check && ./demo.sh    # 34 tests
```

> **Nota sobre `aiken-lang/fuzz`:** si tu imagen `curso-sc` fue construida antes de la Clase 9, el primer `aiken check` necesita red una sola vez para descargar `aiken-lang/fuzz v2.2.0` (después queda en `cardano/build/packages/`). Con una imagen reconstruida desde `curso-smartcontracts-publico` ya viene cacheado.

Cada carpeta tiene su README y un `demo.sh` con los comandos de la presentación.
