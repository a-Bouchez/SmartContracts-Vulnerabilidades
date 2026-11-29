// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

// Proxy vunerable va a guardar `implementation` y `owner` como variables comunes.
// Con delegatecall, el código de la implementación escribe subre el storage del proxy,
// pero la implementación fue compilada sin saber que `implementation` está en el slot 0.
contract ProxyVulnerable {
    address public implementation;  // slot 0
    address public owner;           // slot 1

    constructor(address new_impl) {
        implementation = new_impl;  // logica para el delegateCall en slot 0
        owner = msg.sender;         // owner en slot 1
    }

    // Asi se deberia de cambiar la implementacion legalmente
    function upgradeTo(address new_impl) external {
        require(msg.sender == owner, "only owner"); // si no sos owner no tendrias que poder cambiar la logica
        implementation = new_impl;
    }

    // Por si nos llaman con una Funcion que no tenemos definida
    fallback() external payable {
        (bool ok, bytes memory ret) = implementation.delegatecall(msg.data);
        require(ok, "delegatecall failed"); // si la logica revierte --> proxy revierte
        assembly {
            return(add(ret, 32), mload(ret))
        }
    }

    // Para que me den toda su plata
    receive() external payable {}
}

// Dónde está el bug: cuando alguien llama a setValue(x) sobre el proxy, entra a 
// fallback() → delegatecall a LogicV1 → LogicV1 ejecuta sstore(0, x) sobre el
// storage del proxy → pisa implementation (slot 0), salteándose upgradeTo.