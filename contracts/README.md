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

### Wallet approval and privacy

`IdentityRegistry` stores the wallet address, its approval state, and a boolean result for the jurisdiction check. Compliance staff review the participant's jurisdiction off-chain and submit only `true` or `false`; country, name, and documents are not written to contract storage or events. The boolean is public because contracts need it to enforce transfers, so it should be treated as a public eligibility signal, not as anonymous personal data.

### Simulated custody attestation

`PublishCustodyAttestation.s.sol` reads the simulated custody quantity and the token supply, logs whether custody covers the issued supply, and publishes a dated attestation through `BackingRegistry`. Minting checks the new total supply against the latest valid attestation, so a shortfall automatically blocks further issuance. Existing holders can still transfer while the attestation is valid; an expired or revoked attestation blocks transfers as well. The demo's custody quantity is supplied by the operator and is not an independent proof of real custody.

To publish a new Sepolia observation, set `PRIVATE_KEY`, `SEPOLIA_RPC_URL`, `BACKING_REGISTRY_ADDRESS`, `REGULATED_TOKEN_ADDRESS`, `CUSTODY_QUANTITY`, and `ATTESTATION_VALIDITY`, then run:

```powershell
forge script script/PublishCustodyAttestation.s.sol:PublishCustodyAttestation --rpc-url $env:SEPOLIA_RPC_URL --broadcast
```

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

### Tests and invariants

`FxMarketTest` includes fuzzing for settlement math: for a range of below-screen proposals, seller proceeds plus the spread and early-exit charge must equal the buyer's escrowed amount. `FxMarketInvariantTest` runs randomized sequences of offer creation, proposals, acceptance, cancellation, and expiration. Its invariants assert that market escrow always matches the handler's open-order accounting and that currency total supply is conserved across the seller, buyer, treasury, and market.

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

### Sepolia deployment

`script/DeployOverflow.s.sol` deploys the compliance token, both markets, and the fictional TEUR, TGBP, and TUSD tokens. It approves the deployer and FX escrow contract, registers a one-year demo backing attestation, sets the demonstration FX rates and fees, and mints an initial test balance to the deployer. Rates are admin-configured examples, not live exchange data.

Set `PRIVATE_KEY` and `SEPOLIA_RPC_URL` in the terminal environment, then run:

```powershell
$env:PRIVATE_KEY = "<test-wallet-private-key>"
$env:SEPOLIA_RPC_URL = "<sepolia-rpc-url>"
forge script script/DeployOverflow.s.sol:DeployOverflow --rpc-url $env:SEPOLIA_RPC_URL --broadcast
```

The script prints all deployed contract addresses. Copy them to `frontend/.env.local` using the variable names in `frontend/.env.example`, then restart the frontend. Keep the test wallet private key out of source files and commit history.

To approve a second demo wallet and optionally mint its fictional currencies, set `WALLET_ADDRESS`, `WALLET_JURISDICTION_ALLOWED`, `IDENTITY_REGISTRY_ADDRESS`, `EURO_TOKEN_ADDRESS`, `POUND_TOKEN_ADDRESS`, `DOLLAR_TOKEN_ADDRESS`, and `PRIVATE_KEY`. The jurisdiction variable is a boolean result from an off-chain compliance review; the person's country is never written to the registry. Optional `MINT_EUR`, `MINT_GBP`, and `MINT_USD` values are whole token amounts. Run:

```powershell
forge script script/ApproveDemoWallet.s.sol:ApproveDemoWallet --rpc-url $env:SEPOLIA_RPC_URL --broadcast
```

Use only test wallets and testnet funds for the hackathon demonstration.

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
