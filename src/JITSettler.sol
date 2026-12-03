// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Sandbox} from "./Sandbox.sol";
import {IERC20} from "./interfaces/IERC20.sol";
import {IJITSettler} from "./interfaces/IJITSettler.sol";
import {ISettlerCaller} from "./interfaces/ISettlerCaller.sol";

/// @title JITSettler
/// @notice Executes a builder's posted swap route with an optional caller callback.
contract JITSettler is IJITSettler {
    struct RouteHeader {
        address setter;
        uint64 timestamp;
        uint32 dataLength;
        address executor;
    }

    uint256 private constant _ROUTE_DATA_SLOT = uint256(keccak256("Settler.route.data"));

    /// @notice The sandbox that calls route executors.
    Sandbox public immutable SANDBOX = new Sandbox();

    RouteHeader private _routeHeader;

    // The route the settler is running, set only while its executor runs.
    address private transient _currentSetter;
    address private transient _currentCaller;

    // Counts `setRoute` calls in this transaction, so `swap` can tell whether its callback
    // overwrote the route data it has not loaded yet.
    uint256 private transient _routeWrites;

    /// @inheritdoc IJITSettler
    function setRoute(address executor, bytes calldata data) external override {
        _routeHeader = RouteHeader(msg.sender, uint64(block.timestamp), uint32(data.length), executor);
        _storeRouteData(data);
        unchecked {
            _routeWrites++;
        }
    }

    /// @inheritdoc IJITSettler
    function peek(Request calldata) external view override returns (address setter) {
        RouteHeader storage header = _routeHeader;
        if (_isLive(header)) return header.setter;
    }

    /// @inheritdoc IJITSettler
    function swap(Request calldata req, bool callback) external override returns (uint256 amountOut) {
        (bool live, RouteHeader memory header) = _consumeRoute();
        if (!live) revert NoRoute();

        uint256 amountOutMin = req.amountOutMin;
        if (callback) {
            uint256 writes = _routeWrites;
            (bool accepted, uint256 callbackAmountOutMin) = _askCaller(header.setter);
            if (!accepted || _routeWrites != writes) revert RouteDeclined();
            if (callbackAmountOutMin > amountOutMin) amountOutMin = callbackAmountOutMin;
        }

        bytes memory data = _loadRouteData(header.dataLength);
        return _execute(header, data, req.tokenIn, req.tokenOut, req.amountIn, amountOutMin, req.recipient);
    }

    /// @inheritdoc IJITSettler
    function currentRoute() external view override returns (address setter, address caller) {
        return (_currentSetter, _currentCaller);
    }

    function _consumeRoute() private returns (bool live, RouteHeader memory header) {
        RouteHeader storage stored = _routeHeader;
        if (!_isLive(stored)) return (false, header);

        stored.timestamp = 0;
        header = stored;
        live = true;
    }

    // Calls onJitRouteAvailable(setter) on msg.sender. Any failure, including a caller without code or
    // a short return, counts as a decline.
    function _askCaller(address setter) private returns (bool accepted, uint256 amountOutMin) {
        bytes4 selector = ISettlerCaller.onJitRouteAvailable.selector;
        assembly ("memory-safe") {
            let ptr := mload(0x40)
            mstore(ptr, selector)
            mstore(add(ptr, 0x04), setter)
            let ok := call(gas(), caller(), 0, ptr, 0x24, ptr, 0x20)
            accepted := and(ok, gt(returndatasize(), 0x1f))
            if accepted { amountOutMin := mload(ptr) }
        }
    }

    function _execute(
        RouteHeader memory header,
        bytes memory data,
        address tokenIn,
        address tokenOut,
        uint256 amountIn,
        uint256 amountOutMin,
        address recipient
    ) private returns (uint256 amountOut) {
        _transferFrom(tokenIn, msg.sender, header.executor, amountIn);
        uint256 balanceBefore = IERC20(tokenOut).balanceOf(recipient);
        (address prevSetter, address prevCaller) = (_currentSetter, _currentCaller);
        (_currentSetter, _currentCaller) = (header.setter, msg.sender);
        SANDBOX.run(header.executor, data);
        (_currentSetter, _currentCaller) = (prevSetter, prevCaller);
        uint256 balanceAfter = IERC20(tokenOut).balanceOf(recipient);
        amountOut = balanceAfter > balanceBefore ? balanceAfter - balanceBefore : 0;
        if (amountOut < amountOutMin) revert InsufficientOutput(amountOut, amountOutMin);

        emit JITRoutedV1(
            msg.sender, header.setter, header.executor, tokenIn, tokenOut, recipient, amountIn, amountOutMin, amountOut
        );
    }

    function _isLive(RouteHeader storage header) private view returns (bool) {
        return header.timestamp == block.timestamp;
    }

    function _storeRouteData(bytes calldata data) private {
        uint256 slot = _ROUTE_DATA_SLOT;
        assembly ("memory-safe") {
            for { let offset := 0 } lt(offset, data.length) { offset := add(offset, 0x20) } {
                sstore(add(slot, shr(5, offset)), calldataload(add(data.offset, offset)))
            }
        }
    }

    function _loadRouteData(uint256 length) private view returns (bytes memory data) {
        uint256 slot = _ROUTE_DATA_SLOT;
        assembly ("memory-safe") {
            data := mload(0x40)
            mstore(data, length)
            let start := add(data, 0x20)
            for { let offset := 0 } lt(offset, length) { offset := add(offset, 0x20) } {
                mstore(add(start, offset), sload(add(slot, shr(5, offset))))
            }
            mstore(0x40, add(start, and(add(length, 31), not(31))))
        }
    }

    // Empty returndata counts as success (USDT-style), but only if the token has code.
    function _transferFrom(address token, address from, address to, uint256 amount) private {
        (bool success, bytes memory returnData) = token.call(abi.encodeCall(IERC20.transferFrom, (from, to, amount)));
        if (!success || (returnData.length == 0 ? token.code.length == 0 : !abi.decode(returnData, (bool)))) {
            revert TransferFailed();
        }
    }
}
