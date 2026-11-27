#!/usr/bin/env bash
# Demo de E2 (delegatecall y colisión de storage) para la presentación. Correr desde ethereum/.
cd "$(dirname "$0")"
t() { echo; echo "\$ $*"; "$@"; }
echo "=== 1. EL EXPLOIT: una llamada 'inocente' a setValue secuestra el proxy ==="
t forge test --match-test test_E2_colision_de_storage_secuestra_el_proxy -vv
echo; echo "=== 2. EL MISMO ATAQUE CONTRA EL FIX (EIP-1967): se invierte el resultado ==="
t forge test --match-test test_E2_fix_eip1967_el_mismo_ataque_no_funciona -vv
echo; echo "=== 3. COSTO DEL FIX (gas por llamada) ==="
t forge test --match-contract E2GasTest -vv
echo; echo "=== 4. VARIANTE B: implementación sin inicializar ==="
t forge test --match-test test_E2b -vv
echo; echo "=== 5. HERRAMIENTAS ==="
t slither src/E2_ProxyVulnerable.sol --checklist
t slither-check-upgradeability src/E2_Logic.sol LogicV1 --proxy-name ProxyVulnerable --proxy-filename src/E2_ProxyVulnerable.sol
t slither src/E2_ProxyFixed.sol --checklist
t slither-check-upgradeability src/E2_Logic.sol LogicV1 --proxy-name ProxyFixed --proxy-filename src/E2_ProxyFixed.sol
