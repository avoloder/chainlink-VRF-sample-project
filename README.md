# CryptoAnts

A small on-chain game built on two contracts — an ERC20 egg token and an ERC721 ant NFT — where players buy eggs, hatch ants, and send their ants to lay more eggs. The twist is that laying eggs is not free: it costs a Chainlink VRF call, introduces a cooldown, and carries a death chance.

---

## Contracts

### Egg (ERC20)

A simple, indivisible ERC20 token (`decimals = 0`). Eggs cannot be freely minted or burned — only the CryptoAnts contract is authorized to do so. Players never interact with this contract directly.

### CryptoAnts (ERC721)

The main game contract. Holds the ETH treasury, manages the egg economy, and owns the full game loop.

---

## Game Loop

**1. Buy eggs**
Send ETH to `buyEggs(amount)`. The contract mints that many EGG tokens to your wallet. Any excess ETH is refunded.

**2. Hatch ants**
Call `createAnt()` or `batchCreateAnts(amount)`. Each ant costs one egg, which is burned. You receive an ant NFT in return.

**3. Lay eggs**
Call `layEggs(antId)` to start the egg-laying process. This triggers a Chainlink VRF randomness request and starts a cooldown on that ant. You cannot lay again until the cooldown expires and the previous request is resolved.

**4. Collect eggs**
Once VRF fulfills the request, call `collectEggs(antId)`. Two things can happen:
- The ant survives and a random number of EGG tokens are minted to you
- The ant dies and is burned — no eggs, no refund

**5. Sell ants**
Call `sellAnt(antId, antPrice)` to burn your ant and receive ETH back. The sell price must be strictly lower than the current egg price, making ants worth less than the eggs it took to create them.

---

## Risk Parameters

Governance can tune the following at any time:

| Parameter | Description |
|---|---|
| Egg price | ETH cost per egg, affects the buy-in for the whole game |
| Max death chance | Upper bound on the probability an ant dies when laying eggs, in BPS |
| Max eggs to lay | Maximum number of eggs an ant can produce in a single collection |

---

## Chainlink VRF

Randomness is used in two places — determining how many eggs are laid and whether the ant dies in the process. The two-step flow (`layEggs` then `collectEggs`) is intentional: the contract requests randomness asynchronously and players must wait for fulfillment before collecting. Calling `collectEggs` before the result arrives reverts with `EggsNotLaidYet`.

---

## Governance

The contract owner can update risk parameters, set egg prices and call `emergencyWithdraw` to drain the ETH balance to a specified address.
