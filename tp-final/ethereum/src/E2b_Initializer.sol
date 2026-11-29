// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

// Variante B (estilo Parity): la implementación se despliega sin inicializar.
// El proxy sí se inicializa (en SU storage), pero la implementación, como contrato
// suelto, queda con owner == address(0) e init abierto para cualquiera.

// el init me asigna owner sin ningún chequeo cualquiera puede llamarla sobre la implementación
//  desplegada o re-inicializarla
contract WalletLogic {
    address public owner; // slot 0

    function init(address usr) external {
        owner = usr; // BUG: sin guard, sirve sobre la implementación (y se puede repetir)
    }

    // Ejecuta código ajeno sobre el storage del contexto actual (proxy o implementación).
    function execute(address target, bytes calldata data) external {
        require(msg.sender == owner, "only owner");     // pide que sea el dueno
        (bool ok,) = target.delegatecall(data);         // le permite ejecutar code arbitrario 
        require(ok, "execute failed");                  // en el contexto del contrato
    }
}

// Fix: initialized limita init() a una sola vez en el proxy y el constructor lo bloquea
// en la implementación.
contract WalletLogicFixed {
    address public owner;       // slot 0
    bool private initialized;   // slot 0 (empaquetada con owner)

    constructor() {
        initialized = true;     // storage de la implementación queda bloqueado para siempre
    }

    function init(address usr) external {
        require(!initialized, "already initialized");
        initialized = true;
        owner = usr;
    }

    function execute(address target, bytes calldata data) external {
        require(msg.sender == owner, "only owner");
        (bool ok,) = target.delegatecall(data);
        require(ok, "execute failed");
    }
}
