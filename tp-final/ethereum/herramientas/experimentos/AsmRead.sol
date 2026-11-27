// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;
contract ProxyAsmRead {
    address public owner;
    constructor() { owner = msg.sender; }
    function _impl() internal view returns (address a) { assembly { a := sload(0) } }
    function upgradeTo(address impl) external { require(msg.sender == owner); assembly { sstore(0, impl) } }
    fallback() external payable {
        (bool ok, bytes memory ret) = _impl().delegatecall(msg.data);
        require(ok, "delegatecall failed");
        assembly { return(add(ret, 32), mload(ret)) }
    }
}
