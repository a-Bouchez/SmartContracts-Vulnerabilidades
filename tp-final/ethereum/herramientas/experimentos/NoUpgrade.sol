// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;
contract ProxyNoUpgrade {
    address public implementation;
    constructor(address impl) { implementation = impl; }
    fallback() external payable {
        (bool ok, bytes memory ret) = implementation.delegatecall(msg.data);
        require(ok, "delegatecall failed");
        assembly { return(add(ret, 32), mload(ret)) }
    }
}
