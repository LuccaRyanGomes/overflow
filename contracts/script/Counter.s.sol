// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Script} from "forge-std/Script.sol";
import {Counter} from "../src/Counter.sol";

/// @notice Script de exemplo mantido para validar a configuração local do Foundry.
contract CounterScript is Script {
    Counter public counter;

    function run() external {
        vm.startBroadcast();

        counter = new Counter();

        vm.stopBroadcast();
    }
}
