// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @notice Calls route executors without exposing the settler's token allowances.
contract Sandbox {
    // Revert data longer than this is cut, so copying it back costs the caller little gas.
    uint256 private constant _MAX_REVERT_DATA = 0x104;

    address private immutable SETTLER = msg.sender;

    /// @notice Calls the executor on behalf of the settler.
    /// @dev Anyone can post a route. Executors can check currentRoute on the settler for the
    ///      setter and should account for the input actually received.
    /// @param executor The contract to call.
    /// @param data The calldata passed to the executor.
    function run(address executor, bytes calldata data) external {
        if (msg.sender != SETTLER) revert();
        assembly ("memory-safe") {
            if iszero(extcodesize(executor)) { revert(0, 0) }
            let input := mload(0x40)
            calldatacopy(input, data.offset, data.length)
            if iszero(call(gas(), executor, 0, input, data.length, 0, 0)) {
                let size := returndatasize()
                if gt(size, _MAX_REVERT_DATA) { size := _MAX_REVERT_DATA }
                returndatacopy(input, 0, size)
                revert(input, size)
            }
        }
    }
}
