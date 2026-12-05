// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Script} from "forge-std/Script.sol";
import {console2} from "forge-std/console2.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {BackingRegistry} from "../src/BackingRegistry.sol";

/// @notice Publishes a simulated custodian balance as a time-limited attestation.
contract PublishCustodyAttestation is Script {
    uint256 private constant SEPOLIA_CHAIN_ID = 11_155_111;

    error WrongNetwork(uint256 expectedChainId, uint256 actualChainId);

    function run() external {
        if (block.chainid != SEPOLIA_CHAIN_ID) {
            revert WrongNetwork(SEPOLIA_CHAIN_ID, block.chainid);
        }

        uint256 issuerKey = vm.envUint("PRIVATE_KEY");
        uint256 custodyQuantity = vm.envUint("CUSTODY_QUANTITY");
        uint256 validityPeriod = vm.envUint("ATTESTATION_VALIDITY");
        BackingRegistry registry = BackingRegistry(vm.envAddress("BACKING_REGISTRY_ADDRESS"));
        IERC20 token = IERC20(vm.envAddress("REGULATED_TOKEN_ADDRESS"));

        uint256 issuedSupply = token.totalSupply();
        bool coversIssuedSupply = custodyQuantity >= issuedSupply;

        console2.log("Custody quantity", custodyQuantity);
        console2.log("Issued supply", issuedSupply);
        console2.log("Covers current supply", coversIssuedSupply);

        vm.startBroadcast(issuerKey);
        registry.registerAttestation(custodyQuantity, validityPeriod);
        vm.stopBroadcast();
    }
}
