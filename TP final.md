# TP final - Explicá una vulnerabilidad

Guillermo Cozza, Alexis Starcenbaum Bouchez · E2 (Ethereum) y C5 (Cardano) · Smart contracts 2026

Todo se corrió dentro de la imagen de la cátedra `curso-sc:amd64` (forge 1.7.1, solc 0.8.26, Slither 0.11.6 y Aiken v1.1.21 con stdlib v3.1.0 y fuzz v2.2.0). Las salidas completas están en `ethereum/herramientas/` y `cardano/herramientas/`, y los comandos de la demo en cada `demo.sh`.

## E2 · delegatecall y colisión de storage en proxies

**1. Qué es.** Un proxy guarda el dinero y los datos, y otro contrato guarda la lógica. El proxy ejecuta esa lógica «prestándole» su propio storage. Si los dos usan el mismo casillero para cosas distintas, escribir una variable pisa a la otra; y si el casillero pisado es el que dice quién es la lógica o quién manda, cualquiera se queda con el contrato.

**2. Por qué existe.** En la EVM cada contrato tiene un storage propio de 2²⁵⁶ slots, y Solidity asigna las variables a slots consecutivos por orden de declaración. `delegatecall` ejecuta el bytecode de otro contrato en el contexto del que llama: storage, balance y `msg.sender` son los del proxy. La lógica se compiló creyendo que su `value` vive en el slot 0, pero en el proxy el slot 0 es `implementation`, y nada en el modelo verifica que los dos layouts coincidan. La variante B es la inicialización: la implementación es un contrato suelto con su propio storage, y si nadie llamó a su `init`, cualquiera la toma (es el caso Parity multisig).

**3. Ejemplo mínimo** (`src/E2_ProxyVulnerable.sol`, `src/E2_Logic.sol`).

```solidity
// Proxy                                          // Lógica
address public implementation; // slot 0          uint256 public value;  // slot 0
address public owner;          // slot 1          function setValue(uint256 v) external { value = v; }
function upgradeTo(address i) external { require(msg.sender == owner); implementation = i; }
fallback() external payable { implementation.delegatecall(msg.data); /* devuelve ret */ }
```

**4. Test** (`test_E2_colision_de_storage_secuestra_el_proxy`). (a) `upgradeTo` del atacante revierte. (b) `setValue(uint160(evil))` llamado por el proxy deja `implementation == evil`. (c) `drain()` corre el código del atacante con el balance del proxy y 10 ETH pasan al atacante. Resultado real: `[PASS] test_E2_colision_de_storage_secuestra_el_proxy() (gas: 586280)`. Variante B (`test_E2b_implementacion_sin_inicializar_la_toma_cualquiera`, PASS): el atacante inicializa la implementación, ejecuta un `delegatecall` arbitrario y se lleva el 1 ETH que tenía.

**5. Fix.** `ProxyFixed` guarda `implementation` y `admin` en slots EIP-1967 (`keccak256("eip1967.proxy.implementation") − 1`), y `WalletLogicFixed` bloquea su inicializador en el constructor. El mismo ataque da vuelta el resultado (`test_E2_fix_eip1967_el_mismo_ataque_no_funciona`, PASS): `implementation` no se mueve, `drain()` revierte y los 10 ETH quedan. *Impacto:* no prohíbe ningún uso legítimo de la lógica (el uso normal y el upgrade del admin siguen pasando), pero el proxy ya no puede tener variables comunes, y el fix **no** protege el orden de variables entre V1 y V2, que necesita layouts append-only o ERC-7201. *Costo:* +159 gas por llamada (10.998 → 11.157, un 1,4 %), medido con `E2GasTest` partiendo de frío.

**6. Herramientas.**

|  | ProxyVulnerable | ProxyFixed |
| --- | --- | --- |
| `slither` | `controlled-delegatecall` (High, confianza Media); `missing-zero-check` ×2 (Low); `assembly` y `low-level-calls` (Info); `immutable-states` (Optimization) | `assembly` ×4 y `low-level-calls` (Info) |
| `slither-check-upgradeability` | `order-vars-proxy`, `extra-vars-proxy`, `init-missing` | `init-missing` |

Salida real del checker sobre el vulnerable: `Detector: order-vars-proxy — Different variables between LogicV1 and ProxyVulnerable: LogicV1.value (src/E2_Logic.sol#7) / ProxyVulnerable.implementation (src/E2_ProxyVulnerable.sol#8)`.

*Lectura.* Para `slither` es el caso «detecta otra cosa»: el High marca el `delegatecall` con `msg.data`, que es el patrón proxy funcionando como debe, y no ve la colisión. Además desaparece con el fix por un efecto lateral, que verifiqué con dos variantes (`herramientas/experimentos/`): un proxy sin `upgradeTo` lo sigue disparando, y uno que lee el puntero con `sload` no. El detector depende de que el puntero sea una variable común, no de que haya colisión. Sólo `slither-check-upgradeability` **la detecta**, y porque le damos explícitamente los dos contratos. Variante B: **no la detecta**. `slither` da los mismos hallazgos sobre `WalletLogic` y `WalletLogicFixed`, y el checker dice sólo `init-missing` en ambos: quién puede llamar a `init` y cuántas veces es una propiedad de la intención, no de la sintaxis.

**7. Análogo en Cardano.** No existe tal cual. El validator es una función pura de (datum, redeemer, contexto): no hay `delegatecall` ni un storage propio donde código ajeno escriba. Reutilizar código es compilarlo adentro o referenciar un script cuyo hash se verifica, y corre con su propio contexto. Lo que sí existe es la mitad de la idea: la confusión de layout se vuelve confusión del tipo del datum (C3) y el puntero a la implementación se vuelve un UTXO de configuración que hay que autenticar (C1). Un upgrade es una transacción explícita que migra UTXOs, no un cambio silencioso de puntero, y la inicialización de la variante B se resuelve con un UTXO semilla que sólo puede gastarse una vez.

## C5 · Unbounded inputs (fragmentación del estado)

**1. Qué es.** Un faucet entrega 100 ADA por reclamo y el vuelto vuelve al script. Nadie dice en cuántos pedazos. Un atacante puede hacer volver el vuelto en cientos de monedas chicas; después, reclamar 100 ADA exige juntar tantas en una sola transacción que ya no entra, y el dinero queda trabado sin que nadie lo haya robado.

**2. Por qué existe.** En EUTXO el estado son UTXOs y el validator corre una vez por cada input que se gasta, mirando sólo la transacción que arma quien la envía; ese alguien elige cuántos outputs hay y de qué tamaño. Además cada transacción tiene un presupuesto duro: 16,5 M de memoria (vigente desde el 18/02/2026 según Intersect; hay una propuesta a 17,5 M cuyo resultado no pude confirmar), 10.000 M de pasos de CPU y 16.384 bytes. Si el validator no acota la forma, el atacante decide cuánto va a costar la próxima operación legítima.

**3. Ejemplo mínimo** (`validators/faucet_vulnerable.ak`), traducción del faucet de MLabs. `value_in` y `value_out` suman el valor de los inputs y outputs que están en la dirección del script.

```aiken
pub fn can_claim(own_ref, tx) -> Bool {
  expect Some(own_input) = find_input(tx.inputs, own_ref)
  let addr = own_input.output.address
  value_out(tx.outputs, addr) == assets.difference(
    value_in(tx.inputs, addr), assets.from_lovelace(100_000_000))
}
```

**4. Test** (`vuln_el_vuelto_triturado_en_300_utxos_se_aprueba`). Un UTXO de 1000 ADA, se reclaman 100 y los 900 vuelven en 300 outputs de 3 ADA. El validator aprueba porque la plata cierra: el pase del test es la aprobación indebida (forma de la Clase 9). La transacción es realista: sus outputs miden 11.703 bytes serializados (más 1.409 del script, de 16.384) y su validación cuesta 10,5 M de memoria. El daño llega después: reclamar sobre ese polvo exige juntar 34 inputs de 3 ADA.

| Inputs gastados | Memoria | % del límite | CPU | % del límite |
| --- | --- | --- | --- | --- |
| 1 | 84.549 | 1 % | 0,03 B | 0 % |
| 10 | 4.491.489 | 27 % | 1,69 B | 17 % |
| 25 | 26.495.949 | 161 % | 9,89 B | 99 % |
| 34 (polvo de 3 ADA) | 48.494.361 | 294 % | 18,08 B | 181 % |
| 100 | 411.384.999 | 2.493 % | 153,10 B | 1.531 % |

Cada fila es el costo del test menos el de su control `ctl_*`, que arma la misma tx sin validarla; el test corre el validator una vez por input, como el ledger. El crecimiento es cuadrático: n ejecuciones, cada una recorre n inputs.

**5. Fix** (`validators/faucet_fixed.ak`). Se exige exactamente un input del script y exactamente un output de vuelto, la mitigación de MLabs. Los mismos tests dan vuelta: `fix_el_vuelto_triturado_en_300_utxos_se_rechaza` (PASS). *Impacto:* **prohíbe** reclamar juntando varios UTXOs del script (`fix_prohibe_gastar_dos_inputs_del_script`), por ejemplo consolidar donaciones, que pasarían a necesitar otro redeemer; y deja un único UTXO, es decir contención entre usuarios. *Costo:* el reclamo sano pasa de 84.549 a 86.397 de memoria (+2,2 %) y de 32,52 M a 33,82 M de CPU (+4,0 %); rechazar el ataque cuesta 1,08 M de memoria (7 % del límite) y es lineal.

**6. Herramientas.** `aiken check` compila las dos versiones con `Summary 133 checks, 0 errors, 0 warnings`: **no la detecta**, y no por falta de un patrón sintáctico. El código cumple lo que dice la regla; lo que falta es una propiedad de disponibilidad sobre la forma de las transacciones. Lo que sí la ve es el property test `prop_solo_aprueba_estructura_acotada` («toda tx aprobada tiene 1 input y 1 output del script»): contra el vulnerable da `★ counterexample (1, 2)` en la primera muestra, y contra el fix `PASS [after 100 tests]`. Las ExUnits son el único valor duro y comparable (tabla anterior). Sobre el checklist de la Clase 9: el ítem «¿funciona sin asumir un único input/output del script?» tira en contra del fix. Robustez frente a muchos inputs y costo acotado chocan: el validator vulnerable es inmune a double satisfaction justamente porque suma todos los inputs (`vuln_dos_inputs_no_permiten_reclamar_dos_veces`, PASS), y paga con costo cuadrático.

**7. Análogo en Ethereum.** Existe como el DoS por gas (E3): un array que crece sin límite y un loop que lo recorre, hasta superar el gas del bloque. La diferencia es quién elige la iteración. En Ethereum la hace el contrato sobre su propio estado, que cualquiera puede inflar con un `push`; en EUTXO la elige quien arma la transacción, así que el atacante no infla un array sino que fragmenta el valor, y el costo se conoce antes de enviar (la evaluación es determinista), por lo que la falla aparece al construir la tx y no al ejecutarla. Lo que no existe en Cardano es el otro caso de E3, el pago a una dirección que revierte a propósito, porque un output no ejecuta código del receptor.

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
