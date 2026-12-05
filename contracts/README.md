## Foundry

**Foundry is a blazing fast, portable and modular toolkit for Ethereum application development written in Rust.**

Foundry consists of:

- **Forge**: Ethereum testing framework (like Truffle, Hardhat and DappTools).
- **Cast**: Swiss army knife for interacting with EVM smart contracts, sending transactions and getting chain data.
- **Anvil**: Local Ethereum node, akin to Ganache, Hardhat Network.
- **Chisel**: Fast, utilitarian, and verbose solidity REPL.

## Documentation

https://book.getfoundry.sh/

## Usage

### Permissioned test currencies

`PermissionedCurrency` is the shared ERC-20 implementation for fictional EUR, GBP, and USD tokens. Deploy one instance per currency, using symbols such as `TEUR`, `TGBP`, and `TUSD`, and pass the project's `IdentityRegistry` to each instance. These tokens have six decimals and are for test demonstrations only; they do not represent redeemable money.

Only approved wallets can receive or send these tokens. Any contract that holds them in escrow must also be added to the identity registry as an approved technical wallet.

### FX offers and settlement

`FxMarket` supports offers to sell one currency token and proposals priced in a different token. Buyers escrow their proposed amount; the seller accepts one proposal to settle the exchange. Offers and proposals can be read by ID, and their lifecycle is also recorded in contract events. A buyer can cancel a pending proposal. If a seller cancels or an offer expires, buyers reclaim their separate proposal escrows by cancelling those proposals.

The screen rate is a demonstration value set by a market administrator for each currency pair. It is expressed as quote-currency units per sell-currency unit, scaled by `1e18`. Both tokens use six decimals. Each proposal must be below the screen value, and the contract checks the rate again when the seller accepts it.

The seller pays a structure spread from the proposed amount. If settlement occurs before the offer's `maturesAt` timestamp, an early-exit penalty is also deducted. Both charges go to the configured fee recipient. Example with 30 TEUR, a screen rate of 1 EUR = 1.08 USD, a 1% spread, and a 0.5% early-exit penalty:

```text
Screen value:           30.00 × 1.08 = 32.40 TUSD
Buyer proposal:                              31.50 TUSD
Structure spread:       31.50 × 1%   =  0.315 TUSD
Early-exit penalty:     31.50 × 0.5% =  0.1575 TUSD
Seller receives:        31.50 − 0.315 − 0.1575 = 31.0275 TUSD
Fee recipient receives: 0.315 + 0.1575 = 0.4725 TUSD
```

The seller gets a negotiated exit before maturity without waiting for a redemption date, in exchange for accepting a below-screen proposal and the stated charges. That can provide liquidity when a buyer is available; it does not promise a buyer or a better result than redemption. All rates and tokens are fictional, and the administrator-set screen rate is not a live market feed.

Before using the market, approve the deployed `FxMarket` contract and fee-recipient wallet in `IdentityRegistry`. The market rechecks seller and buyer approvals at settlement. A revocation blocks settlement and leaves the escrowed amounts unchanged until the wallets can complete an allowed return or settlement.

### Build

```shell
$ forge build
```

### Test

```shell
$ forge test
```

### Format

```shell
$ forge fmt
```

### Gas Snapshots

```shell
$ forge snapshot
```

### Anvil

```shell
$ anvil
```

### Deploy

```shell
$ forge script script/Counter.s.sol:CounterScript --rpc-url <your_rpc_url> --private-key <your_private_key>
```

### Cast

```shell
$ cast <subcommand>
```

### Help

```shell
$ forge --help
$ anvil --help
$ cast --help
```
