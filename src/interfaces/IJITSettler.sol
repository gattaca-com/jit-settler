// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @notice Accepts builder-posted routes for ERC-20 swaps.
interface IJITSettler {
    /// @notice An ERC-20 swap request. Amounts are in raw token units.
    struct Request {
        address tokenIn;
        address tokenOut;
        uint256 amountIn;
        uint256 amountOutMin;
        address recipient;
    }

    /// @notice A swap filled through a posted route.
    /// @dev amountOutMin is the effective output floor enforced by the settler.
    event JITRoutedV1(
        address indexed caller,
        address indexed setter,
        address indexed executor,
        address tokenIn,
        address tokenOut,
        address recipient,
        uint256 amountIn,
        uint256 amountOutMin,
        uint256 amountOut
    );

    /// @notice No unconsumed route is live for this block.
    error NoRoute();

    /// @notice The callback declined, returned less than one word, or posted another route.
    error RouteDeclined();

    /// @notice Pulling the input token failed.
    error TransferFailed();

    /// @notice The recipient received less than the effective output floor.
    error InsufficientOutput(uint256 amountOut, uint256 amountOutMin);

    /// @notice Posts a route for this block, replacing any previous route.
    /// @param executor The contract to call after transferring the input to it.
    /// @param data The calldata passed to the executor.
    function setRoute(address executor, bytes calldata data) external;

    /// @notice Returns the setter of the live route, or the zero address if no route is live.
    /// @dev For non-callback swaps, always call peek(req) before deciding whether to call
    ///      swap(req, false), even if no route is live. The builder reads req from peek's
    ///      calldata during simulation. The on-chain lookup only checks for a live route.
    /// @return setter The account that posted the route.
    function peek(Request calldata req) external view returns (address setter);

    /// @notice Runs and consumes the live route. A revert rolls back consumption.
    /// @dev With the callback enabled, the settler calls ISettlerCaller.onJitRouteAvailable before
    ///      loading the route data. A successful swap enforces the greater of the request and
    ///      callback floors.
    /// @param req Swap parameters, including the recipient and minimum output.
    /// @param callback Whether to ask the caller to accept the live route and return an updated floor.
    /// @return amountOut The increase in the recipient's output-token balance after the swap.
    function swap(Request calldata req, bool callback) external returns (uint256 amountOut);

    /// @notice Returns the active route's setter and the caller of swap during executor execution.
    /// @dev Executors and venues can check the setter and caller against the accounts they accept.
    /// @return setter The account that posted the active route, or the zero address outside execution.
    /// @return caller The contract or account that called swap, or the zero address outside execution.
    function currentRoute() external view returns (address setter, address caller);
}
