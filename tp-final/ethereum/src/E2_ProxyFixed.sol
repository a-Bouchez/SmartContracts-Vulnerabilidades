// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

/// Fix: `implementation` y `admin` viven en slots pseudoaleatorios (EIP-1967),
/// calculados como keccak256(string) - 1. Ninguna implementación "normal" va a
/// tener una variable en esos slots, así que no hay colisión con el layout de la lógica.
contract ProxyFixed {
    bytes32 internal constant IMPL_SLOT = bytes32(uint256(keccak256("eip1967.proxy.implementation")) - 1);
    bytes32 internal constant ADMIN_SLOT = bytes32(uint256(keccak256("eip1967.proxy.admin")) - 1);

    constructor(address impl) {
        _set(IMPL_SLOT, impl);
        _set(ADMIN_SLOT, msg.sender);
    }

    function implementation() public view returns (address a) {
        bytes32 s = IMPL_SLOT;
        assembly {
            a := sload(s)
        }
    }

    function admin() public view returns (address a) {
        bytes32 s = ADMIN_SLOT;
        assembly {
            a := sload(s)
        }
    }

    function upgradeTo(address impl) external {
        require(msg.sender == admin(), "only admin");
        _set(IMPL_SLOT, impl);
    }

    fallback() external payable {
        (bool ok, bytes memory ret) = implementation().delegatecall(msg.data);
        require(ok, "delegatecall failed");
        assembly {
            return(add(ret, 32), mload(ret))
        }
    }

    receive() external payable {}

    function _set(bytes32 slot, address a) private {
        assembly {
            sstore(slot, a)
        }
    }
}
