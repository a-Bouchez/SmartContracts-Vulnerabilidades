# experimentos - Por qué desaparece `controlled-delegatecall` en `ProxyFixed`

Al correr `slither` sobre `ProxyVulnerable`, aparece una alerta **High** (`controlled-delegatecall`) que luego desaparece en `ProxyFixed`. A primera vista parecería que Slither detectó la colisión de storage y verificó que el fix con EIP-1967 la resuelve.

Estos dos contratos mínimos (separados de `src/` para no mezclarse con los contratos del TP ni con `forge test`) se crearon para aislar la causa y probar que esa alerta desaparece por un **efecto lateral de la heurística de Slither**, no porque la herramienta entienda la colisión de storage. La salida completa de ambos está en `../experimento_controlled_delegatecall.txt`.

## Contratos

### `NoUpgrade.sol` (`ProxyNoUpgrade`)

- **Qué hace:** define `address public implementation` como una variable de estado común (slot 0), la inicializa únicamente en el `constructor` y **elimina `upgradeTo`** (nadie puede cambiar la implementación después del deploy). Luego delega llamadas en `fallback()`.
- **Qué dice Slither:** **sigue disparando `controlled-delegatecall` (High)**.
- **Qué demuestra:** el detector no depende de que exista una función de upgrade ni de que la implementación sea modificable sino que salta simplemente porque `delegatecall` usa `msg.data` sobre una dirección guardada en una variable de estado común.

### `AsmRead.sol` (`ProxyAsmRead`)

- **Qué hace:** mantiene `upgradeTo` y **sigue guardando la dirección de la implementación en el slot 0** (es decir, **sigue siendo vulnerable a la colisión de storage** con `LogicV1`), pero en lugar de declarar `implementation` como variable de Solidity, lee y escribe el slot 0 directamente con `sload(0)` y `sstore(0, impl)` en `assembly`.
- **Qué dice Slither:** **`controlled-delegatecall` desaparece** (solo quedan `assembly`, `low-level-calls` e `immutable-states`).
- **Qué demuestra:** aunque el bug de colisión sigue presente en el slot 0, leer el puntero con `sload` alcanza para que la heurística de `slither` deje de disparar `controlled-delegatecall`.

## Conclusión

1. `slither` (analizando un solo contrato) **no ve la colisión de storage** ni valida EIP-1967.
2. La desaparición del hallazgo `High` en `ProxyFixed` ocurre únicamente porque `ProxyFixed` lee el slot de implementación con `assembly` (`sload`).
3. La única herramienta que realmente detecta la colisión es `slither-check-upgradeability`, porque compara explícitamente el layout del proxy contra el de `LogicV1`.

## Cómo reproducirlo

Desde `tp-final/ethereum/` dentro del contenedor de la cátedra:

```bash
slither herramientas/experimentos/NoUpgrade.sol
slither herramientas/experimentos/AsmRead.sol
```
