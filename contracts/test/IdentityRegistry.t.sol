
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
        registry.approveIdentity(alice, true);

        assertTrue(registry.isApproved(alice));

        (bool approved, bool revoked, bool jurisdictionAllowed) =
            registry.getIdentity(alice);

        assertTrue(approved);
        assertFalse(revoked);
        assertTrue(jurisdictionAllowed);
    }

    function testRevokeIdentity() public {
        vm.prank(compliance);
        registry.approveIdentity(alice, true);

        vm.prank(compliance);
        registry.revokeIdentity(alice);

        assertFalse(registry.isApproved(alice));

        (, bool revoked,) = registry.getIdentity(alice);
        assertTrue(revoked);
    }

    function testUpdateJurisdictionEligibility() public {
        vm.prank(compliance);
        registry.approveIdentity(alice, true);

        vm.prank(compliance);
        registry.setJurisdictionEligibility(alice, false);

        (, , bool jurisdictionAllowed) = registry.getIdentity(alice);

        assertFalse(jurisdictionAllowed);
    }

    function testReapproveAfterRevocation() public {
        vm.startPrank(compliance);

        registry.approveIdentity(alice, true);
        registry.revokeIdentity(alice);
        registry.approveIdentity(alice, true);

        vm.stopPrank();

        assertTrue(registry.isApproved(alice));

        (, bool revoked, bool jurisdictionAllowed) =
            registry.getIdentity(alice);

        assertFalse(revoked);
        assertTrue(jurisdictionAllowed);
    }

    function testRejectZeroAddress() public {
        vm.prank(compliance);

        vm.expectRevert(IdentityRegistry.InvalidAddress.selector);
        registry.approveIdentity(address(0), true);
    }

    function testRejectUnauthorizedApproval() public {
        vm.prank(unauthorized);

        vm.expectRevert();
        registry.approveIdentity(alice, true);
    }

    function testRejectDuplicateApproval() public {
        vm.startPrank(compliance);

        registry.approveIdentity(alice, true);

        vm.expectRevert(IdentityRegistry.IdentityAlreadyApproved.selector);
        registry.approveIdentity(alice, true);

        vm.stopPrank();
    }
}
