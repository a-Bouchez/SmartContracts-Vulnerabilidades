#!/usr/bin/env bash
# Demo de C5 (unbounded inputs) para la presentación. Correr desde cardano/.
cd "$(dirname "$0")"
t() { echo; echo "\$ $*"; "$@"; }
echo "=== 1. EL BUG: el vuelto triturado en 300 UTXOs se aprueba ==="
t aiken check -m "faucet_vulnerable.{vuln_}"
echo; echo "=== 2. LA PROPIEDAD: contraejemplo contra el vulnerable, pasa contra el fix ==="
t aiken check -m prop_
echo; echo "=== 3. EL FIX: mismo ataque, ahora se rechaza ==="
t aiken check -m "faucet_fixed.{fix_}"
echo; echo "=== 4. EL COSTO: ExUnits (costo_* menos su control ctl_*) ==="
t aiken check -m costo_
