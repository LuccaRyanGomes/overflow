// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Test} from "forge-std/Test.sol";
import {IdentityRegistry} from "../src/IdentityRegistry.sol";
import {PermissionedCurrency} from "../src/PermissionedCurrency.sol";

/// @title PermissionedCurrencyTest
/// @notice Checks decimal precision, issuance, and approved-wallet transfer rules.
contract PermissionedCurrencyTest is Test {
    IdentityRegistry private registry;
    PermissionedCurrency private euro;

    address private admin = address(1);
    address private alice = address(2);
    address private bob = address(3);
    address private unapproved = address(4);

    function setUp() public {
        vm.startPrank(admin);
        registry = new IdentityRegistry(admin);
        registry.approveIdentity(alice, true);
        registry.approveIdentity(bob, true);
        euro = new PermissionedCurrency(
            "Euro Token",
            "TEUR",
            admin,
            address(registry)
        );
        euro.mint(alice, 100 * 10 ** 6);
        vm.stopPrank();
    }

    function testCurrencyUsesSixDecimals() public view {
        assertEq(euro.decimals(), 6);
        assertEq(euro.balanceOf(alice), 100 * 10 ** 6);
    }

    function testApprovedWalletsCanTransfer() public {
        vm.prank(alice);
        euro.transfer(bob, 30 * 10 ** 6);

        assertEq(euro.balanceOf(alice), 70 * 10 ** 6);
        assertEq(euro.balanceOf(bob), 30 * 10 ** 6);
    }

    function testTransferToUnapprovedWalletReverts() public {
        vm.expectRevert(PermissionedCurrency.RecipientNotApproved.selector);
        vm.prank(alice);
        euro.transfer(unapproved, 1);
    }

    function testRevokedSenderCannotTransfer() public {
        vm.prank(admin);
        registry.revokeIdentity(alice);

        vm.expectRevert(PermissionedCurrency.SenderNotApproved.selector);
        vm.prank(alice);
        euro.transfer(bob, 1);
    }

    function testMintRequiresApprovedRecipient() public {
        vm.expectRevert(PermissionedCurrency.RecipientNotApproved.selector);
        vm.prank(admin);
        euro.mint(unapproved, 1);
    }

    function testTransferFromAlsoChecksApproval() public {
        vm.prank(alice);
        euro.approve(bob, 10);

        vm.expectRevert(PermissionedCurrency.RecipientNotApproved.selector);
        vm.prank(bob);
        euro.transferFrom(alice, unapproved, 1);
    }
}
