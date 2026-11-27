// faucet_helpers.ak — constructores de transacciones de prueba compartidos por
// faucet_vulnerable.ak y faucet_fixed.ak, para que ambos validators se midan con
// EXACTAMENTE las mismas transacciones.

use aiken/collection/list
use cardano/address.{Address, from_script}
use cardano/assets
use cardano/transaction.{
  Input, NoDatum, Output, OutputReference, Transaction, placeholder,
}

pub const ada: Int = 1_000_000

pub const claim_amount: Int = 100_000_000

const script_hash: ByteArray = #"fa0ce7"

const tx_id: ByteArray =
  #"0000000000000000000000000000000000000000000000000000000000000000"

pub fn script_address() -> Address {
  from_script(script_hash)
}

pub fn script_output(lovelace: Int) -> Output {
  Output {
    address: script_address(),
    value: assets.from_lovelace(lovelace),
    datum: NoDatum,
    reference_script: None,
  }
}

pub fn script_input(idx: Int, lovelace: Int) -> Input {
  Input {
    output_reference: OutputReference {
      transaction_id: tx_id,
      output_index: idx,
    },
    output: script_output(lovelace),
  }
}

// n inputs del script con `each` lovelace cada uno.
pub fn script_inputs(n: Int, each: Int) -> List<Input> {
  list.range(0, n - 1) |> list.map(fn(i) { script_input(i, each) })
}

// k outputs al script con `each` lovelace cada uno.
pub fn script_outputs(k: Int, each: Int) -> List<Output> {
  list.range(1, k) |> list.map(fn(_) { script_output(each) })
}

// El ledger corre el script UNA VEZ POR CADA input del script, sobre la misma tx.
// Esto modela eso: la tx se aprueba si TODAS esas ejecuciones aprueban. El costo
// (ExUnits) que imprime `aiken check` es entonces el de la transacción completa.
pub fn spend_all(
  tx: Transaction,
  can_claim: fn(OutputReference, Transaction) -> Bool,
) -> Bool {
  list.all(
    tx.inputs,
    fn(i) {
      if i.output.address == script_address() {
        can_claim(i.output_reference, tx)
      } else {
        True
      }
    },
  )
}

// Reclamo sano: 1 UTXO de 1000 ADA, se reclaman 100, el vuelto (900) vuelve en UN output.
pub fn healthy_claim_tx() -> Transaction {
  Transaction {
    ..placeholder,
    inputs: [script_input(0, 1000 * ada)],
    outputs: [script_output(900 * ada)],
  }
}

// Tx del atacante: 1 input de 1000 ADA, reclama 100 y el vuelto de 900 ADA
// vuelve "triturado" en k outputs iguales al script (k debe dividir a 900).
pub fn attack_tx(k: Int) -> Transaction {
  Transaction {
    ..placeholder,
    inputs: [script_input(0, 1000 * ada)],
    outputs: script_outputs(k, 900 * ada / k),
  }
}

// Reclamo de un usuario que sólo encuentra UTXOs de `each` lovelace: tiene que
// juntar n de ellos hasta cubrir los 100 ADA y deja el resto (1 ADA) de vuelto
// en UN output. Los n inputs suman exactamente 101 ADA.
pub fn claim_tx(n: Int) -> Transaction {
  let total = 101 * ada
  let each = total / n
  let last = total - each * { n - 1 }
  Transaction {
    ..placeholder,
    inputs: list.concat(
      script_inputs(n - 1, each),
      [script_input(n - 1, last)],
    ),
    outputs: [script_output(1 * ada)],
  }
}

// El polvo que deja el ataque con k = 300: UTXOs de 3 ADA. Para reclamar 100 ADA
// hay que juntar 34 (= 102 ADA); queda 1 output de vuelto de 2 ADA.
pub fn dust_claim_tx() -> Transaction {
  Transaction {
    ..placeholder,
    inputs: script_inputs(34, 3 * ada),
    outputs: [script_output(2 * ada)],
  }
}

// Tx aritméticamente válida para la regla "vuelve lo que entró menos 100 ADA":
// n inputs del script de 200 ADA y el resto (200n - 100) repartido en k outputs.
pub fn balanced_tx(n: Int, k: Int) -> Transaction {
  let total_out = 200 * ada * n - claim_amount
  let piece = total_out / k
  let last = total_out - piece * { k - 1 }
  Transaction {
    ..placeholder,
    inputs: script_inputs(n, 200 * ada),
    outputs: list.concat(script_outputs(k - 1, piece), [script_output(last)]),
  }
}
