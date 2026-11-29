// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

/// Implementación V1. Escrita "sola", como si fuera un contrato normal:
/// una variable de estado y un setter público. Nada raro, nada peligroso.
contract LogicV1 {
    uint256 public value;   // slot 0 de ESTE contrato

    function setValue(uint256 new_value) external {
        value = new_value;  // guarda new_value en el slot 0
    }
}
