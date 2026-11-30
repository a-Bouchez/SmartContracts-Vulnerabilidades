# lib/ - Helpers compartidos de pruebas para C5

Esta carpeta contiene el código auxiliar compartido por los validators de `validators/`.

## `faucet_helpers.ak`

Define las constantes, constructores de transacciones y la simulación del ledger que usan tanto `faucet_vulnerable.ak` como `faucet_fixed.ak`, para que ambas versiones se prueben y midan con **exactamente las mismas transacciones**:

- **Constantes y constructores base:** `ada` (`1_000_000` lovelace), `claim_amount` (`100 ADA`), `script_address()`, `script_output()`, `script_input()`, `script_inputs(n, each)` y `script_outputs(k, each)`.
- **Simulación del ledger (`spend_all`):** ejecuta `can_claim` **una vez por cada input del script** en la transacción (igual que hace el ledger de Cardano) y aprueba solo si todas las ejecuciones devuelven `True`. Así, las ExUnits que imprime `aiken check` reflejan el costo real de la transacción completa.
- **Escenarios de transacción:**
  - `healthy_claim_tx()`: reclamo normal (1 UTXO de 1000 ADA → 100 ADA reclamados + 1 output de vuelto de 900 ADA).
  - `attack_tx(k)`: tx del atacante que devuelve los 900 ADA de vuelto fragmentados en `k` outputs iguales (con `k = 300`, son 300 UTXOs de 3 ADA).
  - `claim_tx(n)`: reclamo que junta `n` inputs del script (101 ADA totales) y deja 1 ADA de vuelto; se usa para medir cómo escala el costo al crecer `n`.
  - `dust_claim_tx()`: reclamo sobre el polvo que deja `attack_tx(300)` (junta 34 inputs de 3 ADA = 102 ADA, deja 2 ADA de vuelto).
  - `balanced_tx(n, k)`: transacción aritméticamente válida con `n` inputs y `k` outputs de vuelto, usada por el *property test* con `aiken/fuzz`.
