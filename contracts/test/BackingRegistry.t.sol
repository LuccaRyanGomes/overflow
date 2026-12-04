
// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Test} from "forge-std/Test.sol";
import {BackingRegistry} from "../src/BackingRegistry.sol";

contract BackingRegistryTest is Test {
    BackingRegistry public registry;

    address public admin = makeAddr("admin");
    address public issuer = makeAddr("issuer");
    address public unauthorized = makeAddr("unauthorized");

    uint256 public constant VALIDITY_PERIOD = 30 days;
    uint256 public constant BACKING_QUANTITY = 1000;

    function setUp() public {
        registry = new BackingRegistry(admin);

        // O administrador já recebe ISSUER_ROLE no construtor.
        issuer = admin;
    }

    function testRegisterAttestation() public {
        vm.prank(issuer);
        registry.registerAttestation(
            BACKING_QUANTITY,
            VALIDITY_PERIOD
        );

        assertTrue(registry.isAttestationValid());
        assertTrue(registry.hasSufficientBacking(1000));
    }

    function testAttestationExpiration() public {
        vm.prank(issuer);
        registry.registerAttestation(
            BACKING_QUANTITY,
            VALIDITY_PERIOD
        );

        vm.warp(block.timestamp + VALIDITY_PERIOD + 1);

        assertFalse(registry.isAttestationValid());
        assertFalse(registry.hasSufficientBacking(1000));
    }

    function testAttestationValidAtExactExpiration() public {
        vm.prank(issuer);
        registry.registerAttestation(
            BACKING_QUANTITY,
            VALIDITY_PERIOD
        );

        vm.warp(block.timestamp + VALIDITY_PERIOD);

        assertTrue(registry.isAttestationValid());
    }

    function testRevokeAttestation() public {
        vm.prank(issuer);
        registry.registerAttestation(
            BACKING_QUANTITY,
            VALIDITY_PERIOD
        );

        vm.prank(issuer);
        registry.revokeAttestation();

        assertFalse(registry.isAttestationValid());
    }

    function testInsufficientBacking() public {
        vm.prank(issuer);
        registry.registerAttestation(
            BACKING_QUANTITY,
            VALIDITY_PERIOD
        );

        assertFalse(registry.hasSufficientBacking(1001));
        assertTrue(registry.hasSufficientBacking(1000));
    }

    function testRejectUnauthorizedIssuer() public {
        vm.prank(unauthorized);

        vm.expectRevert();
        registry.registerAttestation(
            BACKING_QUANTITY,
            VALIDITY_PERIOD
        );
    }

    function testRejectZeroQuantity() public {
        vm.prank(issuer);

        vm.expectRevert(BackingRegistry.InvalidQuantity.selector);
        registry.registerAttestation(0, VALIDITY_PERIOD);
    }

    function testRejectZeroValidityPeriod() public {
        vm.prank(issuer);

        vm.expectRevert(BackingRegistry.InvalidExpiration.selector);
        registry.registerAttestation(BACKING_QUANTITY, 0);
    }

    function testRejectDuplicateRevocation() public {
        vm.startPrank(issuer);

        registry.registerAttestation(
            BACKING_QUANTITY,
            VALIDITY_PERIOD
        );

        registry.revokeAttestation();

        vm.expectRevert(
            BackingRegistry.AttestationAlreadyRevoked.selector
        );
        registry.revokeAttestation();

        vm.stopPrank();
    }
}