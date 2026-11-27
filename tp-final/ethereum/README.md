# ethereum/ — E2: delegatecall y colisión de storage en proxies

```bash
forge test                 # 8 tests en verde (necesita solc 0.8.26 y lib/forge-std, ya incluida)
./demo.sh                  # la demo de la presentación (tests + Slither)
```

| Archivo | Qué es |
|---|---|
| `src/E2_Logic.sol` | `LogicV1`: implementación "normal" (una variable y un setter). |
| `src/E2_ProxyVulnerable.sol` | Proxy con `implementation` y `owner` en slots 0 y 1. **Vulnerable.** |
| `src/E2_ProxyFixed.sol` | Proxy con slots EIP-1967. **Fix.** |
| `src/E2b_Initializer.sol` | Variante B (estilo Parity): `WalletLogic` (vulnerable) y `WalletLogicFixed`. |
| `test/E2.t.sol` | Exploit, mismo ataque contra el fix, costo en gas, variante B. |
| `herramientas/` | Salidas reales de Slither / slither-check-upgradeability (antes y después). |

Las salidas de `herramientas/` se generaron y verificaron dentro de la imagen de la cátedra `curso-sc:amd64` (forge 1.7.1, solc 0.8.26 y Slither 0.11.6).
Desde la raíz de `tp-final/` se puede correr con `../run-podman.sh bash -lc 'cd /curso/ethereum && forge test && ./demo.sh'`.
