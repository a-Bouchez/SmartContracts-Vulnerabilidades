# herramientas - Salidas de Slither para E2

Esta carpeta guarda las **salidas reales y completas** de las herramientas de análisis estático (`slither` y `slither-check-upgradeability`) ejecutadas sobre los contratos de E2 dentro de la imagen de la cátedra (`curso-sc`, Slither 0.11.6, `solc` 0.8.26), como respaldo del punto 6 del informe.

| Archivo | Qué contiene |
|---|---|
| `slither_vulnerable.txt` | Salida estándar de `slither src/E2_ProxyVulnerable.sol`. |
| `slither_vulnerable_checklist.txt` | Salida con `--checklist` de `slither src/E2_ProxyVulnerable.sol` (dispara `controlled-delegatecall` en High). |
| `slither_fixed_checklist.txt` | Salida con `--checklist` de `slither src/E2_ProxyFixed.sol` (solo alertas `Informational`). |
| `check_upgradeability_vulnerable.txt` | Salida de `slither-check-upgradeability` comparando `LogicV1` contra `ProxyVulnerable` (detecta `order-vars-proxy` y `extra-vars-proxy`). |
| `check_upgradeability_fixed.txt` | Salida de `slither-check-upgradeability` comparando `LogicV1` contra `ProxyFixed` (desaparecen las alertas de colisión de slots). |
| `slither_variante_b.txt` | Salida de `slither` sobre `src/E2b_Initializer.sol` (`WalletLogic` y `WalletLogicFixed`, Variante B). |
| `check_upgradeability_variante_b.txt` | Salida de `slither-check-upgradeability` sobre `WalletLogic` y `WalletLogicFixed` contra `ProxyFixed`. |
| `experimento_controlled_delegatecall.txt` | Salida de `slither` sobre los dos contratos de prueba en `experimentos/`. |
| `experimentos/` | Contratos mínimos que prueban por qué desaparece `controlled-delegatecall` en `ProxyFixed` (ver `experimentos/README.md`). |
