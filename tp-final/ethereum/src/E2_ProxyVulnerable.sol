// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

/// Proxy ingenuo: guarda `implementation` y `owner` como variables comunes.
/// Con delegatecall, el código de la implementación escribe en ESTE storage,
/// pero la implementación fue compilada sin saber que `implementation` está en el slot 0.
contract ProxyVulnerable {
    address public implementation; // slot 0
    address public owner; //          slot 1

    constructor(address impl) {
        implementation = impl;
        owner = msg.sender;
    }

    /// Única vía "legítima" para cambiar la implementación.
    function upgradeTo(address impl) external {
        require(msg.sender == owner, "only owner");
        implementation = impl;
    }

    fallback() external payable {
        (bool ok, bytes memory ret) = implementation.delegatecall(msg.data);
        require(ok, "delegatecall failed");
        assembly {
            return(add(ret, 32), mload(ret))
        }
    }

    receive() external payable {}
}
