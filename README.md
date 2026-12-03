# JIT Settlement

A swap route can go stale before it executes. Earlier transactions move pool prices, open paths through other pools, and bring in fresh quotes from proprietary AMMs. A block builder can search for better routes off-chain against the state where the swap will actually execute.

A builder can collect routes from solvers and simulate them at the swap's position. It can post the best qualifying route immediately before the swap if both the swap and the enclosing transaction succeed in simulation. The integrator can use that route or fall back to its own. Integrators choose which setters they trust with the gas cost of a failed attempt. The settler pulls the specified ERC-20 input amount and checks the recipient's output balance increase against the integrator's floor.

## Integrate a swap

**Ethereum mainnet**

- JIT Settler [`0xbCd2197F1A5Bf0c4F9e0ad1dBf825Cc0AF18b97c`](https://etherscan.io/address/0xbCd2197F1A5Bf0c4F9e0ad1dBf825Cc0AF18b97c)
- Sandbox [`0xBC808386A00473ef21648065036281248ED3bFce`](https://etherscan.io/address/0xBC808386A00473ef21648065036281248ED3bFce)

Import [`IJITSettler`](src/interfaces/IJITSettler.sol) and use `IJITSettler.Request` to pass swap parameters.

A request carries the input and output token addresses, the input amount, the minimum output, and the recipient. Use raw token units and wrap native ETH before using the settler. In simulation, the builder reads the request from `peek` in the basic flow or from `swap` in the callback flow.

### Basic flow

1. Call `peek(req)`. It returns the live route's setter, or the zero address if no route is live.
2. If you accept the setter, make sure the settler has allowance for `req.amountIn` of `req.tokenIn`, and call `swap(req, false)`.
3. Run your default route if there is no accepted setter or if `swap` reverts. A trusted builder only posts a route after both `swap` and the enclosing transaction succeed in simulation, so a revert after accepting the setter is unexpected.

### Callback flow

1. Implement [`ISettlerCaller.onJitRouteAvailable`](src/interfaces/ISettlerCaller.sol) and call `swap(req, true)`. The settler reverts with `NoRoute` if no route is live.
2. In `onJitRouteAvailable(setter)`, authenticate the settler as `msg.sender` and check that you accept the setter. Return your output floor to accept, or revert to decline. The callback runs inside your swap call, so its entry point must be callable while the swap is in progress.
3. Approve the input in advance or inside the callback. An approval made inside the callback rolls back if the swap reverts. The settler enforces the greater of the request and callback floors, so the callback can raise the floor to the output your default route would give.
4. Run your default route on any revert. Falling back is expected when no route is live or your callback declines it. A trusted builder only posts a route if simulation shows that your callback accepts it and both `swap` and the enclosing transaction succeed.

A successful swap emits `JITRoutedV1`.

## Provide routes

Solvers submit candidate routes to the builders they work with. Any builder can post a route with `setRoute(executor, data)`. The latest post replaces the previous route and is usable once successfully in that block. Each consumer chooses which setters it accepts.

The settler sends the input tokens to the executor and invokes it through the sandbox. During execution, the executor and venues can call `currentRoute()` to identify the setter and the caller of `swap`.

## Build

```sh
forge build
```
