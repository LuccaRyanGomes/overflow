
 // SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Test} from "forge-std/Test.sol";
import {IdentityRegistry} from "../src/IdentityRegistry.sol";

contract IdentityRegistryTest is Test {
    IdentityRegistry public registry;

    address public admin = makeAddr("admin");
    address public compliance = makeAddr("compliance");
    address public alice = makeAddr("alice");
    address public unauthorized = makeAddr("unauthorized");

    function setUp() public {
        registry = new IdentityRegistry(admin);

        vm.startPrank(admin);
        registry.grantRole(registry.COMPLIANCE_ROLE(), compliance);
        vm.stopPrank();
    }

    function testApproveIdentity() public {
        vm.prank(compliance);
        registry.approveIdentity(alice, "BR");

        assertTrue(registry.isApproved(alice));

        (bool approved, bool revoked, string memory jurisdiction) =
            registry.getIdentity(alice);

        assertTrue(approved);
        assertFalse(revoked);
        assertEq(jurisdiction, "BR");
    }

    function testRevokeIdentity() public {
        vm.prank(compliance);
        registry.approveIdentity(alice, "BR");

        vm.prank(compliance);
        registry.revokeIdentity(alice);

        assertFalse(registry.isApproved(alice));

        (, bool revoked,) = registry.getIdentity(alice);
        assertTrue(revoked);
    }

    function testUpdateJurisdiction() public {
        vm.prank(compliance);
        registry.approveIdentity(alice, "BR");

        vm.prank(compliance);
        registry.updateJurisdiction(alice, "PT");

        (, , string memory jurisdiction) = registry.getIdentity(alice);

        assertEq(jurisdiction, "PT");
    }

    function testReapproveAfterRevocation() public {
        vm.startPrank(compliance);

        registry.approveIdentity(alice, "BR");
        registry.revokeIdentity(alice);
        registry.approveIdentity(alice, "ES");

        vm.stopPrank();

        assertTrue(registry.isApproved(alice));

        (, bool revoked, string memory jurisdiction) =
            registry.getIdentity(alice);

        assertFalse(revoked);
        assertEq(jurisdiction, "ES");
    }

    function testRejectInvalidJurisdiction() public {
        vm.prank(compliance);

        vm.expectRevert(IdentityRegistry.InvalidJurisdiction.selector);
        registry.approveIdentity(alice, "US");
    }

    function testRejectZeroAddress() public {
        vm.prank(compliance);

        vm.expectRevert(IdentityRegistry.InvalidAddress.selector);
        registry.approveIdentity(address(0), "BR");
    }

    function testRejectUnauthorizedApproval() public {
        vm.prank(unauthorized);

        vm.expectRevert();
        registry.approveIdentity(alice, "BR");
    }

    function testRejectDuplicateApproval() public {
        vm.startPrank(compliance);

        registry.approveIdentity(alice, "BR");

        vm.expectRevert(IdentityRegistry.IdentityAlreadyApproved.selector);
        registry.approveIdentity(alice, "PT");

        vm.stopPrank();
    }
}
