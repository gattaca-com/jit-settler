// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @notice Callback implemented by contracts calling swap with callback enabled.
interface ISettlerCaller {
    /// @notice Accepts the route by returning an output floor, or declines it by reverting.
    /// @dev Check that msg.sender is the settler and that setter is trusted. The settler calls this
    ///      during swap, before pulling tokenIn, so the caller can approve it here.
    /// @param setter The account that posted the route.
    /// @return amountOutMin The caller's minimum output in raw token units.
    function onJitRouteAvailable(address setter) external returns (uint256 amountOutMin);
}
