// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

/// Variante B (estilo Parity): la implementación se despliega sin inicializar.
/// El proxy sí se inicializa (en SU storage), pero la implementación, como contrato
/// suelto, queda con owner == address(0) y `init` abierto para cualquiera.
contract WalletLogic {
    address public owner; // slot 0

    function init(address o) external {
        owner = o; // BUG: sin guard, sirve sobre la implementación (y se puede repetir)
    }

    /// Ejecuta código ajeno sobre el storage de quien lo llame (proxy o implementación).
    function execute(address target, bytes calldata data) external {
        require(msg.sender == owner, "only owner");
        (bool ok,) = target.delegatecall(data);
        require(ok, "execute failed");
    }
}

/// Fix: el constructor "quema" el inicializador de la implementación (equivale al
/// `_disableInitializers()` de OpenZeppelin) y `init` sólo corre una vez por storage.
contract WalletLogicFixed {
    address public owner; // slot 0
    bool private initialized; // slot 0 (empaquetada con owner)

    constructor() {
        initialized = true; // storage de la implementación: bloqueada para siempre
    }

    function init(address o) external {
        require(!initialized, "already initialized");
        initialized = true;
        owner = o;
    }

    function execute(address target, bytes calldata data) external {
        require(msg.sender == owner, "only owner");
        (bool ok,) = target.delegatecall(data);
        require(ok, "execute failed");
    }
}
