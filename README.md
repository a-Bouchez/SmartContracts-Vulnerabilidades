# TP final - Explicá una vulnerabilidad

**E2 · delegatecall y colisión de storage (Ethereum) · C5 · Unbounded inputs (Cardano)**

Guillermo Cozza, Alexis Starcenbaum Bouchez · Smart Contracts 2026

Todo se corrió en la imagen de la cátedra (forge 1.7.1, solc 0.8.26, Slither 0.11.6, Aiken v1.1.21). Las salidas completas están en `herramientas/` de cada carpeta y los comandos de la demo en cada `demo.sh`.

## E2 · delegatecall y colisión de storage en proxies

**\[ALTA\] Un setter inocente pisa la implementación del proxy**

- **Ubicación:** `src/E2_ProxyVulnerable.sol` L8-9 (`implementation` en slot 0, `owner` en slot 1) y `src/E2_Logic.sol` L7 (`value` en slot 0).
- **Descripción:** el proxy y la lógica asignan el slot 0 a variables distintas. Un `setValue(x)` hecho por cualquiera escribe `x` sobre `implementation`, saltándose el control de `upgradeTo`.
- **Impacto:** cualquier usuario reemplaza la lógica por código propio y se lleva los 10 ETH del proxy.
- **Prueba de concepto:** `test_E2_colision_de_storage_secuestra_el_proxy`.
- **Recomendación:** mover `implementation` y `admin` a slots EIP-1967.
- **Estado:** corregido en `src/E2_ProxyFixed.sol` y lo verifica `test_E2_fix_eip1967_el_mismo_ataque_no_funciona`.

**1. Qué es.** Para poder actualizar un contrato, se lo divide en una caja fuerte (fondos y registros) y un manual de instrucciones reemplazable. La caja guarda sus datos en cajones numerados. Si el manual cree que el cajón 0 guarda un número cualquiera, pero la caja ahí guarda qué manual seguir, editar ese número cambia el manual por uno del atacante, que después le entrega todos los fondos.

**2. Por qué existe.** Cada contrato tiene su storage de 2²⁵⁶ slots y Solidity asigna las variables a slots consecutivos por orden de declaración. `delegatecall` corre el bytecode de otro contrato con el storage, el balance y el `msg.sender` del proxy. La lógica se compiló creyendo que `value` vive en el slot 0, y en el proxy ese slot es `implementation`. Nada obliga a que los dos layouts coincidan.

**3. Ejemplo mínimo.**

```solidity
contract ProxyVulnerable {
    address public implementation; // slot 0
    address public owner;          // slot 1
    function upgradeTo(address new_impl) external { require(msg.sender == owner); implementation = new_impl; }
    fallback() external payable {
        (bool ok, bytes memory ret) = implementation.delegatecall(msg.data);
        require(ok); assembly { return(add(ret, 32), mload(ret)) }
    }
}
contract LogicV1 {
    uint256 public value;          // slot 0: colisiona con `implementation`
    function setValue(uint256 new_value) external { value = new_value; }
}
```

**4. Test.** En un solo test:

- (a) `upgradeTo` del atacante revierte
- (b) `setValue(uint160(evil))` deja `implementation == evil`
- (c) `drain()` corre el código del atacante con el balance del proxy y pasan 10 ETH al atacante.

Resultado real: `[PASS] test_E2_colision_de_storage_secuestra_el_proxy() (gas: 586280)`.

**5. Fix y su costo.** `ProxyFixed` guarda `implementation` y `admin` en `keccak256("eip1967.proxy.implementation") - 1` y su equivalente para `admin`, con `sload`/`sstore`, y deja libre el slot 0. El mismo ataque ahora revierte en `drain()` y los 10 ETH quedan en el proxy.

*Costo:* +159 gas por llamada (10.998 a 11.157, +1,4 %), medido en `E2GasTest`.

*Impacto:* no prohíbe ningún uso legítimo (hay un test del `upgradeTo` del admin y de que el estado sobrevive), pero el proxy ya no puede declarar variables comunes y el fix tampoco protege el orden de variables entre V1 y V2 de la lógica.

**6. Herramientas.**

|  | ProxyVulnerable | ProxyFixed |
| --- | --- | --- |
| `slither` | `controlled-delegatecall` (High, confianza Media); `missing-zero-check` ×2 (Low); `assembly`, `low-level-calls`, `naming-convention` (Info); `immutable-states` (Optimization) | `assembly` ×4, `low-level-calls`, `naming-convention` (Info) |
| `slither-check-upgradeability` | `order-vars-proxy`, `extra-vars-proxy`, `init-missing` | `init-missing` |

Extracto real de la salida (salidas completas en `tp-final/ethereum/herramientas/`):

```text
$ slither src/E2_ProxyVulnerable.sol --checklist
Detector: controlled-delegatecall
ProxyVulnerable.fallback() (src/E2_ProxyVulnerable.sol#23-29) uses delegatecall to a input-controlled function id
	- (ok,ret) = implementation.delegatecall(msg.data) (src/E2_ProxyVulnerable.sol#24)
INFO:Slither:src/E2_ProxyVulnerable.sol analyzed (1 contracts with 102 detectors), 7 result(s) found

$ slither src/E2_ProxyFixed.sol --checklist
INFO:Slither:src/E2_ProxyFixed.sol analyzed (1 contracts with 102 detectors), 6 result(s) found

$ slither-check-upgradeability src/E2_Logic.sol LogicV1 --proxy-name ProxyVulnerable --proxy-filename src/E2_ProxyVulnerable.sol
Detector: order-vars-proxy
Different variables between LogicV1 (src/E2_Logic.sol#6-12) and ProxyVulnerable (src/E2_ProxyVulnerable.sol#7-33)
	 LogicV1.value (src/E2_Logic.sol#7)
	 ProxyVulnerable.implementation (src/E2_ProxyVulnerable.sol#8)
Detector: extra-vars-proxy
Extra variables in ProxyVulnerable (src/E2_ProxyVulnerable.sol#7-33): ProxyVulnerable.owner (src/E2_ProxyVulnerable.sol#9)
INFO:Slither:3 findings, 12 detectors run

$ slither-check-upgradeability src/E2_Logic.sol LogicV1 --proxy-name ProxyFixed --proxy-filename src/E2_ProxyFixed.sol
Detector: init-missing
INFO:Slither:1 findings, 12 detectors run
```

`slither` cae en el caso *detecta otra cosa*. El High marca el `delegatecall` con `msg.data`, que es el patrón proxy funcionando como debe, y no ve la colisión. Desaparece con el fix por un efecto lateral, que comprobamos con dos experimentos (`herramientas/experimentos/`): un proxy sin `upgradeTo` lo sigue disparando, y uno que lee el puntero con `sload` no. El detector depende de que el puntero sea una variable común, no de que haya colisión. Sólo `slither-check-upgradeability` *la detecta* (`LogicV1.value` contra `ProxyVulnerable.implementation`), y porque le damos explícitamente los dos contratos.

**7. Análogo en Cardano.** No existe como tal. El validator es una función pura de (datum, redeemer, contexto): no hay `delegatecall` ni un storage propio donde código ajeno escriba. Reutilizar código es compilarlo adentro o referenciar un script por su hash, y corre con su propio contexto. Lo más cercano puede ser confundir el tipo del datum (C3) y confiar en un UTXO de configuración sin autenticar (C1).

**Variante B: implementación sin inicializar (estilo Parity).** `WalletLogic.init` no tiene guard, así que el atacante llama `logic.init(attacker)` directo sobre la implementación, se vuelve dueño y ejecuta código por `delegatecall` (`test_E2b_implementacion_sin_inicializar_la_toma_cualquiera`). El fix fija `initialized = true` en el `constructor` (equivale a `_disableInitializers()`) y el proxy se inicializa una sola vez. Ninguna herramienta la detecta: `slither` y `slither-check-upgradeability` dan los mismos hallazgos antes y después, porque quién puede llamar `init` es una propiedad de la intención. *Salvedad:* en Parity el daño fue congelar fondos con `selfdestruct`, y desde Cancun (EIP-6780) eso ya no borra código; nuestro test muestra la toma de control, no el congelamiento.

## C5 · Unbounded inputs (fragmentación del estado)

**\[ALTA, disponibilidad\] El vuelto de un faucet se puede fragmentar en cientos de UTXOs**

- **Ubicación:** `validators/faucet_vulnerable.ak`, función `can_claim`.
- **Descripción:** el validator exige `valor_out == valor_in - 100 ADA` pero no limita cuántos inputs se gastan ni cuántos outputs vuelven al script.
- **Impacto:** nadie roba fondos, pero quedan trabados: reclamar sobre el polvo exige 34 inputs de 3 ADA y cuesta 48,5 M de memoria, 294 % del límite por transacción.
- **Prueba de concepto:** `vuln_el_vuelto_triturado_en_300_utxos_se_aprueba`.
- **Recomendación:** exigir exactamente un input y un output del script.
- **Estado:** corregido en `validators/faucet_fixed.ak` y lo verifica `fix_el_vuelto_triturado_en_300_utxos_se_rechaza`.

**1. Qué es.** Una caja entrega $100 por reclamo y el vuelto vuelve a la caja. Si las reglas sólo controlan que el total cierre, un atacante devuelve el vuelto en cientos de monedas minúsculas. Cuando la siguiente persona quiere retirar $100 necesita juntar tantas monedas que se pasa del límite del sistema. Nadie robó nada, pero la plata queda trabada.

**2. Por qué existe.** En EUTXO el estado está repartido en UTXOs y quien arma la transacción (no el contrato) elige cuántos outputs crear y de qué monto. El validator corre una vez por cada input del script y sólo mira la transacción que le presentan. Además hay límites duros por transacción: 16,5 M de memoria y 10.000 M de pasos de CPU (el de memoria rige desde el 18/02/2026; hay una propuesta que lo lleva a 17,5 M y no cambia las conclusiones) y 16.384 bytes de tamaño. Sin restricciones sobre la forma de inputs y outputs, el atacante decide cuánto costará la próxima operación legítima.

**3. Ejemplo mínimo** (traducción simplificada del faucet de MLabs).

```aiken
pub fn can_claim(own_ref, tx) -> Bool {
  expect Some(own_input) = find_input(tx.inputs, own_ref)
  let addr = own_input.output.address
  value_out(tx.outputs, addr) == assets.difference(
    value_in(tx.inputs, addr), assets.from_lovelace(100_000_000))
}
```

**4. Test** (pasa mostrando una aprobación indebida como en la clase 9).
Un UTXO de 1000 ADA: se reclaman 100 y los 900 vuelven en 300 outputs de 3 ADA. El validator aprueba porque la plata cierra.
La transacción es válida: sus outputs miden 11.703 bytes en CBOR (300 × 39 + 3) más 1.409 bytes del script (`plutus.json`), de 16.384 permitidos, y su validación cuesta 10,5 M de memoria (64 % del límite). El daño se mide con `aiken check`, que imprime las ExUnits (Aiken no permite afirmar sobre ellas dentro de un test, así que la comparación con el límite se lee a mano). Cada fila es el costo del test `costo_*` menos el de su control `ctl_*`, que arma la misma transacción sin validarla.

| Inputs del script | Memoria | % del límite | CPU | % del límite |
| --- | --- | --- | --- | --- |
| 1 | 84.549 | 1 % | 0,03 B | 0 % |
| 10 | 4.491.489 | 27 % | 1,69 B | 17 % |
| 25 | 26.495.949 | 161 % | 9,89 B | 99 % |
| 34 (polvo de 3 ADA) | 48.494.361 | 294 % | 18,08 B | 181 % |
| 100 | 411.384.999 | 2.493 % | 153,10 B | 1.531 % |

El crecimiento es cuadrático: el validator corre n veces y cada una recorre n inputs.

**5. Fix y su costo.** Se exige exactamente un input del script y exactamente un output de vuelto (`when (from_script, to_script) is { ([_], [cont]) -> ...; _ -> False }`). El mismo ataque de 300 outputs ahora se rechaza.

*Costo:* el reclamo sano pasa de 84.549 a 86.397 de memoria (+2,2 %) y de 32,52 M a 33,82 M de CPU (+4,0 %). Rechazar el ataque cuesta 1,08 M de memoria (7 % del límite), medido en k = 300, y recorre los outputs una sola vez. El script compilado pasa de 1.409 a 1.100 bytes.

*Impacto:* prohíbe reclamar juntando varios UTXOs del script (`fix_prohibe_gastar_dos_inputs_del_script`), por ejemplo para consolidar donaciones, y deja un único UTXO, lo que genera contención entre usuarios.

**6. Herramientas.** `aiken check` compila las dos versiones con 0 errores y 0 warnings: *no la detecta* porque la regla de valor está bien y lo que falta es una propiedad de disponibilidad sobre la forma de la transacción. Lo que sí la expone es el property test `prop_solo_aprueba_estructura_acotada` («toda tx aprobada tiene 1 input y 1 output del script»): contra el vulnerable da `counterexample (1, 2)` en la primera muestra, y contra el fix `PASS [after 100 tests]`. Pero esa propiedad es, literalmente, el fix escrito como una propiedad, por lo que sólo la escribe quien ya conoce el bug.

Extracto real de la salida (salida completa en `tp-final/cardano/herramientas/aiken_check_completo.txt`):

```text
$ aiken check
    ┍━ faucet_fixed ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    │ PASS [mem:   5.67 M, cpu:   2.00 B] fix_el_vuelto_triturado_en_300_utxos_se_rechaza
    │ PASS [after 100 tests] prop_solo_aprueba_estructura_acotada
    ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━ with --seed=1311816276 → 10 tests | 10 passed | 0 failed
    ┍━ faucet_vulnerable ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    │ PASS [mem:  15.10 M, cpu:   5.01 B] vuln_el_vuelto_triturado_en_300_utxos_se_aprueba
    │ PASS [after   1 test] prop_solo_aprueba_estructura_acotada
    │ ★ counterexample
    │ │ (1, 2)
    │ PASS [mem:  49.09 M, cpu:  18.25 B] costo_claim_sobre_polvo_de_3_ada
    ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━━ with --seed=1311816276 → 24 tests | 24 passed | 0 failed
      Summary 133 checks, 0 errors, 0 warnings
```

El checklist de la Clase 8 aplicado a los dos validators:

| Ítem del checklist | Vulnerable | Fix |
| --- | --- | --- |
| ¿Es robusto si hay outputs extra inesperados al script? | ❌ aprueba 300 outputs | ✅ lo rechaza |
| ¿Rechaza una tx que gasta varios inputs de este script? | ❌ (`vuln_dos_inputs_con_un_solo_reclamo_pasan`) | ✅ (`fix_prohibe_gastar_dos_inputs_del_script`) |
| ¿Funciona sin asumir un único input/output del script? | ✅ | ❌ asume exactamente uno |

Los dos últimos ítems chocan: el vulnerable es inmune a double satisfaction porque suma todos los inputs y paga con costo cuadrático mientras que el fix acota el costo y prohíbe juntar UTXOs.

**7. Análogo en Ethereum.** El DoS por gas (E3): un array que crece sin límite y un loop que lo recorre hasta superar el gas del bloque. La diferencia es quién elige la iteración. En Ethereum la hace el contrato sobre su propio estado, que cualquiera puede inflar con un `push`. En EUTXO la elige quien arma la transacción, así que el atacante fragmenta el valor en lugar de inflar un array, y el costo se conoce antes de enviar (la evaluación es determinista): la falla aparece al construir la transacción y no al ejecutarla.

## Cómo reproducir

Desde `tp-final/`: `./run-podman.sh test` (8 tests de Foundry y 34 de Aiken) y `./run-podman.sh demo` (tests, Slither y ExUnits).
