// faucet_fixed.ak — fix de C5: estructura acotada.
//
// La regla de plata es la misma que en faucet_vulnerable.ak. Se agrega lo que
// faltaba, que es la forma de la transacción (mitigación de MLabs):
//
//   - exactamente UN input del script (el que se está gastando), y
//   - exactamente UN output que vuelve al script (el vuelto).
//
// Así el estado del faucet NO se puede fragmentar: siempre es un único UTXO, y
// reclamar cuesta lo mismo hoy y dentro de un año.

use aiken/collection/list
use aiken/fuzz
use cardano/assets
use cardano/transaction.{OutputReference, Transaction, find_input}
use faucet_helpers.{
  ada, attack_tx, balanced_tx, claim_amount, claim_tx, healthy_claim_tx,
  script_output, spend_all,
}

pub fn can_claim(own_ref: OutputReference, tx: Transaction) -> Bool {
  expect Some(own_input) = find_input(tx.inputs, own_ref)
  let addr = own_input.output.address
  let from_script = list.filter(tx.inputs, fn(i) { i.output.address == addr })
  let to_script = list.filter(tx.outputs, fn(o) { o.address == addr })
  when (from_script, to_script) is {
    // un solo input del script y un solo output de vuelta: la plata tiene que cerrar
    ([_], [cont]) ->
      cont.value == assets.difference(
        own_input.output.value,
        assets.from_lovelace(claim_amount),
      )
    // cualquier otra forma se rechaza
    _ -> False
  }
}

validator faucet_fixed {
  spend(
    _datum: Option<Data>,
    _redeemer: Data,
    own_ref: OutputReference,
    self: Transaction,
  ) {
    can_claim(own_ref, self)
  }

  else(_) {
    fail
  }
}

// ---------------------------------------------------------------------------
// Los tests de faucet_vulnerable.ak, apuntados al fix: el resultado se da vuelta.
// ---------------------------------------------------------------------------

test fix_reclamo_normal_pasa() {
  spend_all(healthy_claim_tx(), can_claim)
}

test fix_reclamo_que_se_lleva_de_mas_falla() {
  let tx =
    Transaction {
      ..healthy_claim_tx(),
      outputs: [script_output(800 * ada)],
    }
  !spend_all(tx, can_claim)
}

// El MISMO ataque de faucet_vulnerable.ak (vuelto en 300 outputs): ahora se rechaza.
test fix_el_vuelto_triturado_en_300_utxos_se_rechaza() {
  !spend_all(attack_tx(300), can_claim)
}

// El mínimo fragmento posible: el vuelto en 2 outputs ya se rechaza.
test fix_el_vuelto_en_2_outputs_se_rechaza() {
  !spend_all(attack_tx(2), can_claim)
}

// Lo que el fix PROHÍBE: reclamar juntando varios UTXOs del script en una tx
// (aunque la plata cierre y sea un uso "legítimo", p. ej. consolidar donaciones).
test fix_prohibe_gastar_dos_inputs_del_script() {
  !spend_all(claim_tx(2), can_claim)
}

// ---------------------------------------------------------------------------
// Propiedad: la misma de faucet_vulnerable.ak (que ahí falla): toda tx aprobada
// tiene 1 input y 1 output del script. Acá tiene que pasar [after 100 tests].
// ---------------------------------------------------------------------------

test prop_solo_aprueba_estructura_acotada(
  (n, k) via fuzz.tuple(fuzz.int_between(1, 5), fuzz.int_between(1, 5)),
) {
  let aprobada = spend_all(balanced_tx(n, k), can_claim)
  !aprobada || ( n == 1 && k == 1 )
}

// La propiedad no es vacua: la forma 1-1 SÍ se aprueba.
test prop_control_1_input_1_output_se_aprueba() {
  spend_all(balanced_tx(1, 1), can_claim)
}

// ---------------------------------------------------------------------------
// Costo (ExUnits): mismas transacciones y mismos controles que en el módulo vulnerable.
//     costo del validator = costo(costo_*) - costo(ctl_*)
// ---------------------------------------------------------------------------

test ctl_claim_n001() {
  list.length(claim_tx(1).inputs) == 1
}

test costo_fix_claim_n001() {
  spend_all(claim_tx(1), can_claim)
}

// Control del peor caso del fix: la tx del atacante (300 outputs) se rechaza, pero antes
// hay que recorrer los outputs una vez (lineal, no cuadrático). Su costo de validación es
// costo(fix_el_vuelto_triturado_en_300_utxos_se_rechaza) - costo(ctl_ataque_k300).
test ctl_ataque_k300() {
  list.length(attack_tx(300).outputs) == 300
}
