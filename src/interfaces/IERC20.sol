// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @notice ERC-20 operations used by the settler.
interface IERC20 {
    function balanceOf(address account) external view returns (uint256);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
}
