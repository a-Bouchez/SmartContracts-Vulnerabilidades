# validators/ - Validators vulnerable y arreglado para C5

Esta carpeta contiene las dos versiones del faucet en Aiken (Plutus V3) junto con sus tests unitarios, *property tests* y mediciones de ExUnits.

## `faucet_vulnerable.ak`

- **Qué hace el validator:** implementa un faucet que entrega `100 ADA` por reclamo. Mediante `value_in` y `value_out` suma todo el valor que entra y sale de la dirección del script y verifica únicamente la igualdad aritmética `value_out == value_in - 100 ADA`.
- **Por qué es vulnerable:** controla el monto total pero no la **estructura** de la transacción (ni cuántos outputs vuelven al script ni cuántos inputs se gastan). Un atacante puede partir el vuelto en cientos de UTXOs chicos; después, juntar `n` UTXOs hace que el validator corra `n` veces recorriendo `n` inputs (costo cuadrático $O(n^2)$ que supera los límites de ExUnits).
- **Qué incluyen sus 24 tests:**
  - `vuln_*`: reclamo normal, control de monto, el exploit (`vuln_el_vuelto_triturado_en_300_utxos_se_aprueba`, que pasa mostrando la aprobación indebida) y controles de *double satisfaction*.
  - `prop_solo_aprueba_estructura_acotada`: *property test* marcado `fail once` que encuentra el contraejemplo mínimo `(1, 2)` (1 input, 2 outputs).
  - `ctl_*` y `costo_*`: pares de control (solo arma la tx) y validación (arma y valida) para aislar el costo puro del validator (`costo_* - ctl_*`) desde `n = 1` hasta `n = 100` y sobre el polvo de 3 ADA (`n = 34`).

## `faucet_fixed.ak`

- **Qué hace el validator:** aplica el fix de estructura acotada. Filtra los inputs y outputs del script y exige por *pattern matching* `([_], [cont])` **exactamente 1 input del script y exactamente 1 output de vuelto**, verificando que `cont.value == own_input.output.value - 100 ADA`. Cualquier otra forma devuelve `False`.
- **Qué resuelve y qué sacrifica:** impide fragmentar el estado (incluso partir el vuelto en 2 outputs se rechaza) y mantiene el costo de validación acotado, a cambio de prohibir gastar múltiples UTXOs del script en una misma transacción y dejar un único UTXO (contención entre usuarios).
- **Qué incluyen sus 10 tests:**
  - `fix_*`: los mismos casos del vulnerable ahora con el resultado invertido (`fix_el_vuelto_triturado_en_300_utxos_se_rechaza`, `fix_el_vuelto_en_2_outputs_se_rechaza`) y el test que documenta el trade-off (`fix_prohibe_gastar_dos_inputs_del_script`).
  - `prop_solo_aprueba_estructura_acotada`: la misma propiedad sin `fail once`, que pasa las 100 muestras aleatorias, junto con `prop_control_1_input_1_output_se_aprueba` para confirmar que no es vacua.
  - `ctl_*` y `costo_fix_claim_n001`: mediciones de ExUnits para comparar el reclamo sano (+2,2 % memoria, +4,0 % CPU) y el costo lineal de rechazar el ataque de 300 outputs (~1,08 M memoria).
