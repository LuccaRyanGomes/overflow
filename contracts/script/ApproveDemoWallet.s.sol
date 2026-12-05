// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Script} from "forge-std/Script.sol";

import {IdentityRegistry} from "../src/IdentityRegistry.sol";
import {PermissionedCurrency} from "../src/PermissionedCurrency.sol";

/// @title ApproveDemoWallet
/// @notice Registers one demo wallet and optionally mints fictional FX balances.
contract ApproveDemoWallet is Script {
    uint256 private constant SEPOLIA_CHAIN_ID = 11_155_111;
    uint256 private constant CURRENCY_DECIMALS = 1e6;

    error WrongNetwork(uint256 expectedChainId, uint256 actualChainId);

    function run() external {
        if (block.chainid != SEPOLIA_CHAIN_ID) {
            revert WrongNetwork(SEPOLIA_CHAIN_ID, block.chainid);
        }

        uint256 adminKey = vm.envUint("PRIVATE_KEY");
        address wallet = vm.envAddress("WALLET_ADDRESS");
        bool jurisdictionAllowed = vm.envOr("WALLET_JURISDICTION_ALLOWED", true);
        IdentityRegistry registry = IdentityRegistry(vm.envAddress("IDENTITY_REGISTRY_ADDRESS"));

        vm.startBroadcast(adminKey);
        if (!registry.isApproved(wallet)) {
            registry.approveIdentity(wallet, jurisdictionAllowed);
        } else {
            registry.setJurisdictionEligibility(wallet, jurisdictionAllowed);
        }

        _mintIfRequested(PermissionedCurrency(vm.envAddress("EURO_TOKEN_ADDRESS")), wallet, "MINT_EUR");
        _mintIfRequested(PermissionedCurrency(vm.envAddress("POUND_TOKEN_ADDRESS")), wallet, "MINT_GBP");
        _mintIfRequested(PermissionedCurrency(vm.envAddress("DOLLAR_TOKEN_ADDRESS")), wallet, "MINT_USD");
        vm.stopBroadcast();
    }

    /// @dev Keeps balances optional so the same script can set up a seller or a buyer.
    function _mintIfRequested(PermissionedCurrency token, address wallet, string memory amountVariable) private {
        uint256 wholeTokens = vm.envOr(amountVariable, uint256(0));
        if (wholeTokens > 0) token.mint(wallet, wholeTokens * CURRENCY_DECIMALS);
    }
}
