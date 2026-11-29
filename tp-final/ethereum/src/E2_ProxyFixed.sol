// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

// Ahora `implementation` y `admin` viven en slots pseudoaleatorios (EIP-1967),
// calculados como keccak256(string) - 1. Ninguna implementación "normal" va a
// tener una variable en esos slots, así que no hay colisión con el layout de la lógica.
contract ProxyFixed {
    // son constant porque de esa manera no ocupan ningun slot del storage
    bytes32 internal constant IMPL_SLOT = bytes32(uint256(keccak256("eip1967.proxy.implementation")) - 1);
    bytes32 internal constant ADMIN_SLOT = bytes32(uint256(keccak256("eip1967.proxy.admin")) - 1);
    // usamos -1 Porque si alguien usara un hash puro, en teoría podría colisionar con un mapping (que también hashea conkeccak256).
    // restar 1 nos garantiza que no tengamos una preimagen de hash conocida

    constructor(address new_impl) {
        _set(IMPL_SLOT, new_impl);
        _set(ADMIN_SLOT, msg.sender);
    }

    // lee directo del slot, lo tenemos que copiar para que se pueda hacer
    function implementation() public view returns (address a) {
        bytes32 s = IMPL_SLOT;
        assembly {
            a := sload(s)
        }
    }

    // lo mismo
    function admin() public view returns (address a) {
        bytes32 s = ADMIN_SLOT;
        assembly {
            a := sload(s)
        }
    }

    function upgradeTo(address new_impl) external {
        require(msg.sender == admin(), "only admin");
        _set(IMPL_SLOT, new_impl);
    }

    // igual que antes pero obtiene la dir logica del slot llamando a implementation
    fallback() external payable {
        (bool ok, bytes memory ret) = implementation().delegatecall(msg.data);
        require(ok, "delegatecall failed");
        assembly {
            return(add(ret, 32), mload(ret))
        }
    }

    receive() external payable {}

    // escribe diractamente sobre el slot
    function _set(bytes32 slot, address a) private {
        assembly {
            sstore(slot, a)
        }
    }
}

// Como ahora el proxy llama a Implementation() para obtener la implementacion, vamos a tener un
// overhead de Salto/Retorno que nos hace gastar mas gas.