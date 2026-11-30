# TP final - Explicá una vulnerabilidad

Guillermo Cozza, Alexis Starcenbaum Bouchez · E2 (Ethereum) y C5 (Cardano) · Smart contracts 2026

Todo se corrió dentro de la imagen de la cátedra `curso-sc:amd64` (forge 1.7.1, solc 0.8.26, Slither 0.11.6 y Aiken v1.1.21 con stdlib v3.1.0 y fuzz v2.2.0). Las salidas completas están en `tp-final/ethereum/herramientas/` y `tp-final/cardano/herramientas/`, y los comandos de la demo en cada `demo.sh`.

## E2 · delegatecall y colisión de storage en proxies

### 1. Qué es?

Como un contrato no se puede editar una vez publicado, para actualizarlo se divide en una **caja fuerte** (fondos y registros) y un **manual de instrucciones** reemplazable. La caja guarda sus datos en **cajones numerados**: si guarda en el cajón 0 qué manual seguir, pero el manual cree que ahí vive un número público cualquiera que se puede modificar, al editar ese dato un atacante sobrescribe el cajón 0 con su propio manual. En la llamada siguiente, la caja lo obedece y le entrega todos los fondos.

### 2. Por qué existe?

En la EVM cada contrato tiene un storage propio de $2^{256}$ slots, y Solidity asigna las variables a slots consecutivos por orden de declaración. `delegatecall` ejecuta el bytecode de otro contrato en el contexto del que llama: **storage**, **balance** y **msg.sender** son los del **proxy**. La lógica se compiló creyendo que su `value` vive en el slot 0, pero en el proxy el slot 0 es `implementation`, y nunca se pide que coincidan.

### 3. Ejemplo

(`tp-final/ethereum/src/E2_ProxyVulnerable.sol`, `tp-final/ethereum/src/E2_Logic.sol`).

```solidity
// Proxy (E2_ProxyVulnerable.sol)
contract ProxyVulnerable {
    address public implementation; // slot 0
    address public owner;          // slot 1

    function upgradeTo(address new_impl) external {
        require(msg.sender == owner, "only owner");
        implementation = new_impl;
    }

    fallback() external payable {
        (bool ok, bytes memory ret) = implementation.delegatecall(msg.data);
        require(ok, "delegatecall failed");
        assembly { return(add(ret, 32), mload(ret)) }
    }
}

// Lógica (E2_Logic.sol)
contract LogicV1 {
    uint256 public value; // slot 0 (colisiona con `implementation` del proxy)

    function setValue(uint256 new_value) external {
        value = new_value;
    }
}
```

### 4. Test

(`test_E2_colision_de_storage_secuestra_el_proxy`)

- (a) `upgradeTo` del atacante revierte.
- (b) `setValue(uint160(evil))` llamado por el proxy deja `implementation == evil`.
- (c) `drain()` corre el código del atacante con el balance del proxy y 10 ETH pasan al atacante.

Resultado real: `[PASS] test_E2_colision_de_storage_secuestra_el_proxy() (gas: 586280)`.

### 5. Fix

Para evitar que los layouts se superpongan, `ProxyFixed` saca `implementation` y `admin` de los slots    secuenciales y los aloja en posiciones pseudoaleatorias según el estándar **EIP-1967** (`keccak256("eip1967.proxy.implementation") - 1` y su equivalente para `admin`), accediendo directo con `sload`/`sstore` para dejar libre el slot 0 de la lógica.

Si corremos el mismo ataque sobre esta versión, el resultado se invierte (`test_E2_fix_eip1967_el_mismo_ataque_no_funciona`, PASS): `setValue` solo modifica el slot 0 sin alterar el puntero de implementación, `drain()` revierte y los 10 ETH siguen a salvo en el proxy. Esto no bloquea ningún caso de uso legítimo, aunque impide declarar variables de estado comunes en el proxy y tampoco protege el orden de variables entre versiones sucesivas de la lógica (V1 y V2).
Al *Costo* se le suma 159 de gas por llamada a la funcion `implementation()` (de 10.998 a 11.157, un +1,4 %), medido en `E2GasTest`.

### 6. Herramientas

|  | ProxyVulnerable | ProxyFixed |
| --- | --- | --- |
| `slither` | `controlled-delegatecall` (High, confianza Media); `missing-zero-check` ×2 (Low); `assembly`, `low-level-calls` y `naming-convention` (Info); `immutable-states` (Optimization) | `assembly` ×4, `low-level-calls` y `naming-convention` (Info) |
| `slither-check-upgradeability` | `order-vars-proxy`, `extra-vars-proxy`, `init-missing` | `init-missing` |

Salida de la Herramienta:

```text
$ slither src/E2_ProxyVulnerable.sol --checklist
Detector: controlled-delegatecall
ProxyVulnerable.fallback() (src/E2_ProxyVulnerable.sol#23-29) uses delegatecall to a input-controlled function id
	- (ok,ret) = implementation.delegatecall(msg.data) (src/E2_ProxyVulnerable.sol#24)
INFO:Slither:src/E2_ProxyVulnerable.sol analyzed (1 contracts with 102 detectors), 7 result(s) found
Summary
 - [controlled-delegatecall](#controlled-delegatecall) (1 results) (High)
 - [missing-zero-check](#missing-zero-check) (2 results) (Low)
 - [assembly](#assembly) (1 results) (Informational)
 - [low-level-calls](#low-level-calls) (1 results) (Informational)
 - [naming-convention](#naming-convention) (1 results) (Informational)
 - [immutable-states](#immutable-states) (1 results) (Optimization)

$ slither src/E2_ProxyFixed.sol --checklist
INFO:Slither:src/E2_ProxyFixed.sol analyzed (1 contracts with 102 detectors), 6 result(s) found
Summary
 - [assembly](#assembly) (4 results) (Informational)
 - [low-level-calls](#low-level-calls) (1 results) (Informational)
 - [naming-convention](#naming-convention) (1 results) (Informational)

$ slither-check-upgradeability src/E2_Logic.sol LogicV1 --proxy-name ProxyVulnerable --proxy-filename src/E2_ProxyVulnerable.sol
Detector: init-missing
Initializable contract not found, the contract does not follow a standard initalization schema.
Detector: order-vars-proxy
Different variables between LogicV1 (src/E2_Logic.sol#6-12) and ProxyVulnerable (src/E2_ProxyVulnerable.sol#7-33)
	 LogicV1.value (src/E2_Logic.sol#7)
	 ProxyVulnerable.implementation (src/E2_ProxyVulnerable.sol#8)
Detector: extra-vars-proxy
Extra variables in ProxyVulnerable (src/E2_ProxyVulnerable.sol#7-33): ProxyVulnerable.owner (src/E2_ProxyVulnerable.sol#9)
INFO:Slither:3 findings, 12 detectors run

$ slither-check-upgradeability src/E2_Logic.sol LogicV1 --proxy-name ProxyFixed --proxy-filename src/E2_ProxyFixed.sol
Detector: init-missing
Initializable contract not found, the contract does not follow a standard initalization schema.
INFO:Slither:1 findings, 12 detectors run
```

Para `slither` es el caso `detecta otra cosa`: el High marca el `delegatecall` con `msg.data`, que es el patrón proxy funcionando como debe, y no ve la colisión. Además desaparece con el fix por un efecto lateral que verificamos con dos variantes (`tp-final/ethereum/herramientas/experimentos/`): un proxy sin `upgradeTo` lo sigue disparando, y uno que lee el puntero con `sload` no. El detector depende de que el puntero sea una variable común, no de que haya colisión. Sólo `slither-check-upgradeability` **la detecta**, y porque le damos explícitamente los dos contratos.

**En criollo, qué está viendo cada herramienta:**

- **`slither` (mirando un contrato solo):** no tiene forma de saber si hay colisión porque ni siquiera conoce a `LogicV1`. Cuando analiza `ProxyVulnerable`, prende la alerta `High` (`controlled-delegatecall`) simplemente porque ve un `delegatecall` reenviando lo que manda el usuario (`msg.data`) hacia una dirección guardada en una variable común. Es decir, se queja del patrón proxy en sí, no del bug de storage. El resto son advertencias menores. Al pasar a `ProxyFixed`, la alerta `High` desaparece de casualidad: no porque Slither entienda que arreglamos la colisión, sino porque al leer el puntero directo con `sload` su heurística deja de dispararse.
- **`slither-check-upgradeability` (comparando proxy y lógica juntos):** esta sí engancha el problema real, justamente porque le pasamos los dos contratos y compara sus cajones (slots) uno contra uno. En `ProxyVulnerable` te señala exacto dónde está la colisión: te avisa que el slot 0 no coincide (`LogicV1.value` choca con `ProxyVulnerable.implementation`, detector `order-vars-proxy`) y que el proxy además tiene variables de más (`owner` en el slot 1, detector `extra-vars-proxy`). Con `ProxyFixed`, esas dos alertas desaparecen porque el proxy dejó los slots 0 y 1 libres para la lógica.

### 7. Análogo en Cardano

No existe como tal. El validator es una función pura de (datum, redeemer, contexto) y no hay `delegatecall` ni un storage propio donde código ajeno escriba. Reutilizar código es compilarlo adentro o referenciar un script cuyo hash se verifica, y corre con su propio contexto. Lo más cercano a la misma clase de error se divide en dos: confundir el tipo del datum (C3) y confiar en un UTXO de configuración no autenticado (C1).

### Variante B · Implementación sin inicializar (caso Parity)

El enunciado de E2 menciona una segunda vulnerabilidad ligada al patrón proxy: como un `constructor` en la implementación escribe en el storage de la implementación y no en el del proxy, suele reemplazarse por una función pública `init`. El problema es que la implementación queda desplegada como un contrato independiente con su propio storage: si nadie llamó a su `init`, queda con `owner == address(0)` y cualquiera puede tomarla directamente (es el mecanismo del *second hack* de Parity multisig).

Qué hicimos (`tp-final/ethereum/src/E2b_Initializer.sol`, `tp-final/ethereum/test/E2.t.sol`):

- **Ejemplo vulnerable y exploit (`WalletLogic`):** en `test_E2b_implementacion_sin_inicializar_la_toma_cualquiera` (PASS), el proxy se inicializa con `alice`, pero el atacante llama directo a `logic.init(attacker)`, se vuelve dueño de la implementación y usa `execute` (un `delegatecall` arbitrario) para llevarse el 1 ETH que tenía.
- **Fix (`WalletLogicFixed`):** agrega un flag `initialized` y lo fija en `true` dentro del `constructor()` (equivalente a `_disableInitializers()` de OpenZeppelin). Así bloquea para siempre el storage de la implementación, mientras el proxy mantiene su propio storage en `false` y puede inicializarse una sola vez (`test_E2b_fix_la_implementacion_queda_bloqueada_y_el_proxy_se_inicializa_una_vez`, PASS).
- **Herramientas:** **no la detectan**. Tanto `slither` como `slither-check-upgradeability` arrojan exactamente los mismos hallazgos sobre `WalletLogic` y `WalletLogicFixed` (`controlled-delegatecall` en `execute` y solo `init-missing` en el checker, ver `tp-final/ethereum/herramientas/slither_variante_b.txt` y `check_upgradeability_variante_b.txt`): quién puede llamar a `init` y cuántas veces es una propiedad de la intención, no de la sintaxis.

## C5 · Unbounded inputs (fragmentación del estado)

### 1. Qué es?

Supongamos que tenemos una **caja** donde cualquiera puede retirar $100 por vez, siempre que devuelva el vuelto exacto a la caja. Si las reglas solo controlan que el **monto total** cierre, pero no en **cuántos pedazos** vuelve, un atacante puede retirar sus $100 y devolver el resto cambiado en cientos de monedas minúsculas. Cuando la siguiente persona quiere retirar $100, necesita juntar tantas monedas que se pasa del límite que acepta el sistema dejando la plata ahí. Nadie la robó, pero queda **trabada para siempre** ya que no se puede retirar los pequenos fragmentos.

### 2. Por qué existe?

En el modelo EUTXO el estado no vive en una única variable, sino distribuido en UTXOs, y es quien arma la transacción (no el contrato) quien elige cuántos outputs crear y con qué monto cada uno.
El validator se ejecuta una vez por cada input del script que se consume y solo inspecciona la
transacción que le presentan. Como además Cardano impone límites duros por transacción (**16,5 M de memoria**, **10.000 M de pasos de CPU** y **16.384 bytes** de tamaño), si el validator no restringe la estructura de inputs y outputs, un atacante puede fragmentar el estado y terminar decidiendo cuánto va a costar la próxima operación legítima.

### 3. Ejemplo

(`tp-final/cardano/validators/faucet_vulnerable.ak`), traducción del faucet de MLabs. `value_in` y `value_out` suman el valor de los inputs y outputs que están en la dirección del script.

```aiken
pub fn can_claim(own_ref, tx) -> Bool {
  expect Some(own_input) = find_input(tx.inputs, own_ref)
  let addr = own_input.output.address
  value_out(tx.outputs, addr) == assets.difference(
    value_in(tx.inputs, addr), assets.from_lovelace(100_000_000))
}
```

### 4. Test

(`vuln_el_vuelto_triturado_en_300_utxos_se_aprueba`).
Un UTXO de 1000 ADA, se reclaman 100 y los 900 vuelven en 300 outputs de 3 ADA. El validator aprueba porque la plata cierra pero el pase del test es la aprobación indebida. La transacción es realista: sus outputs miden 11.703 bytes serializados (más 1.409 del script, de 16.384) y su validación cuesta 10,5 M de memoria. El daño llega después: reclamar sobre ese polvo exige juntar 34 inputs de 3 ADA.

| Inputs gastados | Memoria | % del límite | CPU | % del límite |
| --- | --- | --- | --- | --- |
| 1 | 84.549 | 1 % | 0,03 B | 0 % |
| 10 | 4.491.489 | 27 % | 1,69 B | 17 % |
| 25 | 26.495.949 | 161 % | 9,89 B | 99 % |
| 34 (polvo de 3 ADA) | 48.494.361 | 294 % | 18,08 B | 181 % |
| 100 | 411.384.999 | 2.493 % | 153,10 B | 1.531 % |

Cada fila es el costo del test menos el de su control `ctl_*`, que arma la misma tx sin validarla; el test corre el validator una vez por input, como el ledger. El crecimiento es cuadrático: n ejecuciones, cada una recorre n inputs.

### 5. Fix

Se exige exactamente un input del script y exactamente un output de vuelto de esa manera ya no se puede devolver el vuelto en 300 outputs de 3 ADA. Ahora tests como `fix_el_vuelto_triturado_en_300_utxos_se_rechaza` pasan.

*Impacto:* **prohíbe** reclamar juntando varios UTXOs del script (`fix_prohibe_gastar_dos_inputs_del_script`), por ejemplo consolidar donaciones, que pasarían a necesitar otro redeemer, y deja un único UTXO (generando contención entre usuarios).

*Costo:* el reclamo sano pasa de 84.549 a 86.397 de memoria (+2,2 %) y de 32,52 M a 33,82 M de CPU (+4,0 %). Rechazar el ataque cuesta 1,08 M de memoria (7 % del límite) y es lineal su crecimiento.

### 6. Herramientas

Salida de la Herramienta (extracto; salida completa en `tp-final/cardano/herramientas/aiken_check_completo.txt`):

```text
$ aiken check
    ┍━ faucet_fixed ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    │ PASS [mem: 116.75 K, cpu:  42.45 M] fix_reclamo_normal_pasa
    │ PASS [mem:   5.67 M, cpu:   2.00 B] fix_el_vuelto_triturado_en_300_utxos_se_rechaza
    │ PASS [mem: 104.37 K, cpu:  36.95 M] fix_prohibe_gastar_dos_inputs_del_script
    │ PASS [after 100 tests] prop_solo_aprueba_estructura_acotada
    │ PASS [mem:  37.35 K, cpu:  10.13 M] ctl_claim_n001
    │ PASS [mem: 123.75 K, cpu:  43.95 M] costo_fix_claim_n001
    │ PASS [mem:   4.59 M, cpu:   1.30 B] ctl_ataque_k300
    ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━ with --seed=1311816276 → 10 tests | 10 passed | 0 failed

    ┍━ faucet_vulnerable ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    │ PASS [mem: 114.90 K, cpu:  41.15 M] vuln_reclamo_normal_pasa
    │ PASS [mem:  15.10 M, cpu:   5.01 B] vuln_el_vuelto_triturado_en_300_utxos_se_aprueba
    │ PASS [after   1 test] prop_solo_aprueba_estructura_acotada
    │ ★ counterexample
    │ │ (1, 2)
    │ PASS [mem:  37.35 K, cpu:  10.13 M] ctl_claim_n001
    │ PASS [mem: 121.90 K, cpu:  42.65 M] costo_claim_n001
    │ PASS [mem: 596.25 K, cpu: 172.30 M] ctl_claim_sobre_polvo_de_3_ada
    │ PASS [mem:  49.09 M, cpu:  18.25 B] costo_claim_sobre_polvo_de_3_ada
    │ PASS [mem: 413.42 M, cpu: 153.68 B] costo_claim_n100
    ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━━ with --seed=1311816276 → 24 tests | 24 passed | 0 failed

      Summary 133 checks, 0 errors, 0 warnings
```

`aiken check` compila las dos versiones con `Summary 133 checks, 0 errors, 0 warnings`: **no la detecta**, y no por falta de un patrón sintáctico. El código cumple lo que dice la regla pero lo que falta es una propiedad de disponibilidad sobre la forma de las transacciones.

Lo que sí la ve es el property test `prop_solo_aprueba_estructura_acotada` («toda tx aprobada tiene 1 input y 1 output del script»): contra el vulnerable da `★ counterexample (1, 2)` en la primera muestra, y contra el fix `PASS [after 100 tests]`.

Las ExUnits son el único valor duro y comparable (tabla anterior). Sobre el checklist de auditoría: el ítem «¿funciona sin asumir un único input/output del script?» tira en contra del fix.

Robustez frente a muchos inputs y costo acotado chocan: el validator vulnerable es inmune a double satisfaction justamente porque suma todos los inputs (`vuln_dos_inputs_no_permiten_reclamar_dos_veces`, PASS), y paga con costo cuadrático.

**En criollo, qué está viendo cada herramienta:**

- **`aiken check` (el compilador):** compila las dos versiones limpio (`0 errors, 0 warnings`). No se queja de nada porque el código vulnerable no tiene errores de sintaxis ni de tipos: la cuenta de plata cierra perfecto. El compilador no puede adivinar que te faltó limitar en cuántos pedazos vuelve el vuelto.
- **El *property test* y las ExUnits:** acá sí salta el bug. Cuando le pedimos que pruebe automáticamente transacciones con distintas combinaciones de inputs y outputs, contra el vulnerable encuentra enseguida el contraejemplo mínimo `(1, 2)` (1 input y 2 outputs de vuelto), mientras que contra el fix pasan los 100 intentos. Además, las ExUnits que imprime Aiken muestran con números reales cómo el costo se dispara al juntar muchos inputs.
- **El *checklist* de auditoría (la tensión del diseño):** el ítem que pregunta si el validator funciona con múltiples inputs del script choca contra nuestro fix. El validator vulnerable sí permite juntar varios inputs (y como suma todos, evita *double satisfaction*), pero paga ese lujo con un costo cuadrático que habilita el ataque. El fix acota el costo para siempre, pero a cambio prohíbe gastar más de un UTXO del script en la misma transacción.

### 7. Análogo en Ethereum

Existe como el DoS por gas (E3): un array que crece sin límite y un loop que lo recorre, hasta superar el gas del bloque. La diferencia es quién elige la iteración. En Ethereum la hace el contrato sobre su propio estado, que cualquiera puede inflar con un `push`.
En EUTXO la elige quien arma la transacción, así que el atacante no infla un array sino que fragmenta el valor, y el costo se conoce antes de enviar (la evaluación es determinista), por lo que la falla aparece al construir la tx y no al ejecutarla.

## Cómo reproducir

Desde `tp-final/`, usando la imagen Podman de la cátedra (`curso-sc:amd64` en Intel/AMD o `curso-sc:arm64` en Apple Silicon):

```bash
# Opción 1: script incluido (corre todo dentro del contenedor)
./run-podman.sh test     # 8 tests de Foundry + 34 tests de Aiken
./run-podman.sh demo     # demos completas (tests + Slither + ExUnits)

# Opción 2: entrar al contenedor manualmente (igual que en el repo de la materia)
podman run -it --rm -u root -v "$PWD":/curso:z curso-sc:amd64
cd /curso/ethereum && forge test && ./demo.sh     # 8 tests + Slither
cd /curso/cardano  && aiken check && ./demo.sh    # 34 tests
```
