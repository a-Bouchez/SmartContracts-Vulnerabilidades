// faucet_vulnerable.ak — C5: unbounded inputs (fragmentación del estado).
//
// MATERIAL DE ENSEÑANZA. No usar en producción.
//
// Un faucet: el script custodia fondos y cada reclamo se lleva 100 ADA. La regla
// (traducción a Aiken del ejemplo de MLabs, "Common Plutus Vulnerabilities"):
//
//     valor que vuelve al script  ==  valor que entró desde el script  -  100 ADA
//
// Verifica la plata, pero NO dice nada de la ESTRUCTURA: cuántos outputs vuelven
// al script ni cuántos inputs del script se gastan juntos. El vuelto puede
// volver "diluido" en cientos de UTXOs chicos. Después, reclamar 100 ADA exige
// juntar muchos de esos UTXOs en una sola tx, y el costo explota (cuadrático).

use aiken/collection/list
use aiken/fuzz
use cardano/address.{Address}
use cardano/assets.{Value}
use cardano/transaction.{
  Input, Output, OutputReference, Transaction, find_input, placeholder,
}
use faucet_helpers.{
  ada, attack_tx, balanced_tx, claim_amount, claim_tx, dust_claim_tx,
  healthy_claim_tx, spend_all,
}

// Valor total de los inputs que viven en `addr`.
fn value_in(inputs: List<Input>, addr: Address) -> Value {
  list.foldl(
    inputs,
    assets.zero,
    fn(i, acc) {
      if i.output.address == addr {
        assets.merge(acc, i.output.value)
      } else {
        acc
      }
    },
  )
}

// Valor total de los outputs que van a `addr`.
fn value_out(outputs: List<Output>, addr: Address) -> Value {
  list.foldl(
    outputs,
    assets.zero,
    fn(o, acc) {
      if o.address == addr {
        assets.merge(acc, o.value)
      } else {
        acc
      }
    },
  )
}

// VULNERABLE: controla el valor, no la estructura.
pub fn can_claim(own_ref: OutputReference, tx: Transaction) -> Bool {
  expect Some(own_input) = find_input(tx.inputs, own_ref)
  let addr = own_input.output.address
  value_out(tx.outputs, addr) == assets.difference(
    value_in(tx.inputs, addr),
    assets.from_lovelace(claim_amount),
  )
}

validator faucet_vulnerable {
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
// Tests: el comportamiento "feliz" y el bug
// ---------------------------------------------------------------------------

// Caso feliz: un UTXO de 1000 ADA, se reclaman 100, el vuelto vuelve en UN output.
test vuln_reclamo_normal_pasa() {
  spend_all(healthy_claim_tx(), can_claim)
}

// Control: si el vuelto no cierra, rechaza (el validator sí cuida la plata).
test vuln_reclamo_que_se_lleva_de_mas_falla() {
  let tx =
    Transaction {
      ..healthy_claim_tx(),
      outputs: [faucet_helpers.script_output(800 * ada)],
    }
  !spend_all(tx, can_claim)
}

// EL BUG. Mismo reclamo legítimo de 100 ADA, pero el vuelto de 900 ADA vuelve
// "triturado" en 300 outputs de 3 ADA. El validator lo APRUEBA: la plata cierra.
// Este test PASA, y ese pase es la aprobación indebida (forma de la Clase 9).
test vuln_el_vuelto_triturado_en_300_utxos_se_aprueba() {
  spend_all(attack_tx(300), can_claim)
}

// Control (double satisfaction): gastar dos inputs NO permite reclamar dos veces. La regla
// suma TODOS los inputs del script, así que un solo reclamo de 100 ADA cubre la tx entera.
// Es lo que protege de double satisfaction, y también lo que vuelve cuadrático el costo.
test vuln_dos_inputs_no_permiten_reclamar_dos_veces() {
  let tx =
    Transaction {
      ..placeholder,
      inputs: faucet_helpers.script_inputs(2, 150 * ada),
      outputs: [faucet_helpers.script_output(100 * ada)],
    }
  !spend_all(tx, can_claim)
}

test vuln_dos_inputs_con_un_solo_reclamo_pasan() {
  let tx =
    Transaction {
      ..placeholder,
      inputs: faucet_helpers.script_inputs(2, 150 * ada),
      outputs: [faucet_helpers.script_output(200 * ada)],
    }
  spend_all(tx, can_claim)
}

// ---------------------------------------------------------------------------
// Propiedad: "toda tx que se aprueba tiene estructura acotada: 1 input y 1 output
// del script". Contra el validator VULNERABLE tiene que FALLAR: está marcada
// `fail`, así que `aiken check` queda en verde y el test documenta el bug.
// Para ver el contraejemplo, sacale el `fail` (ver cardano/herramientas/).
// ---------------------------------------------------------------------------

test prop_solo_aprueba_estructura_acotada(
  (n, k) via fuzz.tuple(fuzz.int_between(1, 5), fuzz.int_between(1, 5)),
) fail once {
  let aprobada = spend_all(balanced_tx(n, k), can_claim)
  !aprobada || ( n == 1 && k == 1 )
}

// ---------------------------------------------------------------------------
// Costo (ExUnits). `aiken check` imprime mem/cpu de cada test.
// Para atribuir el costo al VALIDATOR y no a armar la tx dentro del test, cada
// medición tiene un control `ctl_*` que construye la misma tx sin validarla:
//     costo del validator = costo(costo_*) - costo(ctl_*)
// ---------------------------------------------------------------------------

test ctl_ataque_k001() {
  list.length(attack_tx(1).outputs) == 1
}

test ctl_ataque_k100() {
  list.length(attack_tx(100).outputs) == 100
}

test ctl_ataque_k300() {
  list.length(attack_tx(300).outputs) == 300
}

test costo_ataque_k001() {
  spend_all(attack_tx(1), can_claim)
}

test costo_ataque_k100() {
  spend_all(attack_tx(100), can_claim)
}

test costo_ataque_k300() {
  spend_all(attack_tx(300), can_claim)
}

test ctl_claim_n001() {
  list.length(claim_tx(1).inputs) == 1
}

test ctl_claim_n010() {
  list.length(claim_tx(10).inputs) == 10
}

test ctl_claim_n025() {
  list.length(claim_tx(25).inputs) == 25
}

test ctl_claim_n050() {
  list.length(claim_tx(50).inputs) == 50
}

test ctl_claim_n100() {
  list.length(claim_tx(100).inputs) == 100
}

test costo_claim_n001() {
  spend_all(claim_tx(1), can_claim)
}

test costo_claim_n010() {
  spend_all(claim_tx(10), can_claim)
}

test costo_claim_n025() {
  spend_all(claim_tx(25), can_claim)
}

test costo_claim_n050() {
  spend_all(claim_tx(50), can_claim)
}

test costo_claim_n100() {
  spend_all(claim_tx(100), can_claim)
}

// El polvo concreto que deja el ataque (UTXOs de 3 ADA): reclamar 100 ADA exige 34.
test ctl_claim_sobre_polvo_de_3_ada() {
  list.length(dust_claim_tx().inputs) == 34
}

test costo_claim_sobre_polvo_de_3_ada() {
  spend_all(dust_claim_tx(), can_claim)
}
