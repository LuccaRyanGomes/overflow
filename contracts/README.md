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
