// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Script} from "forge-std/Script.sol";
import {console2} from "forge-std/console2.sol";

import {IdentityRegistry} from "../src/IdentityRegistry.sol";
import {BackingRegistry} from "../src/BackingRegistry.sol";
import {ComplianceManager} from "../src/ComplianceManager.sol";
import {RegulatedToken} from "../src/RegulatedToken.sol";
import {SecondaryMarket} from "../src/SecondaryMarket.sol";
import {PermissionedCurrency} from "../src/PermissionedCurrency.sol";
import {FxMarket} from "../src/FxMarket.sol";

/// @title DeployOverflow
/// @notice Deploys the compliance demo and the tokenized FX market as one Sepolia setup.
contract DeployOverflow is Script {
    uint256 private constant SEPOLIA_CHAIN_ID = 11_155_111;
    uint256 private constant INITIAL_SUPPLY_BACKING = 1_000;
    uint256 private constant MAX_CONCENTRATION = 100;
    uint256 private constant HOLDING_PERIOD = 30 days;
    uint256 private constant CURRENCY_DECIMALS = 1e6;

    error WrongNetwork(uint256 expectedChainId, uint256 actualChainId);

    function run() external {
        if (block.chainid != SEPOLIA_CHAIN_ID) {
            revert WrongNetwork(SEPOLIA_CHAIN_ID, block.chainid);
        }

        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerKey);

        vm.startBroadcast(deployerKey);

        IdentityRegistry identityRegistry = new IdentityRegistry(deployer);
        BackingRegistry backingRegistry = new BackingRegistry(deployer);
        ComplianceManager complianceManager = new ComplianceManager(
            deployer, address(identityRegistry), address(backingRegistry), MAX_CONCENTRATION, HOLDING_PERIOD
        );
        RegulatedToken regulatedToken =
            new RegulatedToken(deployer, "Overflow Quota", "OVQ", address(complianceManager));
        SecondaryMarket quotaMarket = new SecondaryMarket(deployer, address(regulatedToken), deployer);

        PermissionedCurrency euro = new PermissionedCurrency("Euro Token", "TEUR", deployer, address(identityRegistry));
        PermissionedCurrency pound =
            new PermissionedCurrency("Pound Token", "TGBP", deployer, address(identityRegistry));
        PermissionedCurrency dollar =
            new PermissionedCurrency("Dollar Token", "TUSD", deployer, address(identityRegistry));
        FxMarket fxMarket = new FxMarket(
            deployer, address(identityRegistry), address(euro), address(pound), address(dollar), deployer, 100, 50
        );

        identityRegistry.approveIdentity(deployer, true);
        identityRegistry.approveIdentity(address(fxMarket), true);
        regulatedToken.grantRole(regulatedToken.MARKET_ROLE(), address(quotaMarket));
        backingRegistry.registerAttestation(INITIAL_SUPPLY_BACKING, 365 days);

        euro.mint(deployer, 1_000 * CURRENCY_DECIMALS);
        pound.mint(deployer, 1_000 * CURRENCY_DECIMALS);
        dollar.mint(deployer, 1_000 * CURRENCY_DECIMALS);

        fxMarket.setScreenRate(FxMarket.Currency.EUR, FxMarket.Currency.USD, 1.08e18);
        fxMarket.setScreenRate(FxMarket.Currency.EUR, FxMarket.Currency.GBP, 0.86e18);
        fxMarket.setScreenRate(FxMarket.Currency.GBP, FxMarket.Currency.USD, 1.25e18);
        fxMarket.setScreenRate(FxMarket.Currency.USD, FxMarket.Currency.EUR, 0.925925925925925925e18);
        fxMarket.setScreenRate(FxMarket.Currency.GBP, FxMarket.Currency.EUR, 1.162790697674418604e18);
        fxMarket.setScreenRate(FxMarket.Currency.USD, FxMarket.Currency.GBP, 0.8e18);

        vm.stopBroadcast();

        console2.log("IdentityRegistry", address(identityRegistry));
        console2.log("BackingRegistry", address(backingRegistry));
        console2.log("ComplianceManager", address(complianceManager));
        console2.log("RegulatedToken", address(regulatedToken));
        console2.log("SecondaryMarket", address(quotaMarket));
        console2.log("TEUR", address(euro));
        console2.log("TGBP", address(pound));
        console2.log("TUSD", address(dollar));
        console2.log("FxMarket", address(fxMarket));
    }
}
