
// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Test} from "forge-std/Test.sol";
import {IdentityRegistry} from "../src/IdentityRegistry.sol";
import {BackingRegistry} from "../src/BackingRegistry.sol";
import {ComplianceManager} from "../src/ComplianceManager.sol";

contract ComplianceManagerTest is Test {
    IdentityRegistry identityRegistry;
    BackingRegistry backingRegistry;
    ComplianceManager complianceManager;

    address admin = address(1);
    address sender = address(2);
    address recipient = address(3);
    address unauthorized = address(4);

    uint256 constant MAX_CONCENTRATION = 100;
    uint256 constant HOLDING_PERIOD = 30 days;

    function setUp() public {
        vm.startPrank(admin);

        identityRegistry = new IdentityRegistry(admin);
        backingRegistry = new BackingRegistry(admin);

        complianceManager = new ComplianceManager(
            admin,
            address(identityRegistry),
            address(backingRegistry),
            MAX_CONCENTRATION,
            HOLDING_PERIOD
        );

        // Registra uma atestação válida de lastro.
        backingRegistry.registerAttestation(1000, 365 days);

        // Aprova as duas carteiras.
        identityRegistry.approveIdentity(sender, "BR");
        identityRegistry.approveIdentity(recipient, "PT");

        vm.stopPrank();
    }

    // ------------------------------------------------
    // TRANSFERÊNCIA VÁLIDA
    // ------------------------------------------------

    function testValidTransfer() public {
        bool result = complianceManager.validateTransfer(
            sender,
            recipient,
            50,
            50,
            20
        );

        assertTrue(result);
    }

    // ------------------------------------------------
    // AUTOTRANSFERÊNCIA
    // ------------------------------------------------

    function testRevertSelfTransfer() public {
        vm.expectRevert(
            ComplianceManager.SelfTransferNotAllowed.selector
        );

        complianceManager.validateTransfer(
            sender,
            sender,
            10,
            50,
            20
        );
    }

    // ------------------------------------------------
    // QUANTIDADE
    // ------------------------------------------------

    function testRevertZeroAmount() public {
        vm.expectRevert(ComplianceManager.InvalidAmount.selector);

        complianceManager.validateTransfer(
            sender,
            recipient,
            0,
            50,
            20
        );
    }

    // ------------------------------------------------
    // ELEGIBILIDADE
    // ------------------------------------------------

    function testRevertSenderNotApproved() public {
        vm.expectRevert(
            ComplianceManager.SenderNotApproved.selector
        );

        complianceManager.validateTransfer(
            unauthorized,
            recipient,
            10,
            50,
            20
        );
    }

    function testRevertRecipientNotApproved() public {
        vm.expectRevert(
            ComplianceManager.RecipientNotApproved.selector
        );

        complianceManager.validateTransfer(
            sender,
            unauthorized,
            10,
            50,
            20
        );
    }

    function testRevertRevokedSender() public {
        vm.prank(admin);
        identityRegistry.revokeIdentity(sender);

        vm.expectRevert(
            ComplianceManager.SenderNotApproved.selector
        );

        complianceManager.validateTransfer(
            sender,
            recipient,
            10,
            50,
            20
        );
    }

    // ------------------------------------------------
    // JURISDIÇÃO
    // ------------------------------------------------

    function testRevertSenderJurisdictionNotAllowed() public {
        vm.prank(admin);
        complianceManager.setJurisdiction("BR", false);

        vm.expectRevert(
            ComplianceManager.SenderJurisdictionNotAllowed.selector
        );

        complianceManager.validateTransfer(
            sender,
            recipient,
            10,
            50,
            20
        );
    }

    function testRevertRecipientJurisdictionNotAllowed() public {
        vm.prank(admin);
        complianceManager.setJurisdiction("PT", false);

        vm.expectRevert(
            ComplianceManager.RecipientJurisdictionNotAllowed.selector
        );

        complianceManager.validateTransfer(
            sender,
            recipient,
            10,
            50,
            20
        );
    }

    function testRevertUnsupportedJurisdiction() public {
        vm.expectRevert(
            ComplianceManager.UnsupportedJurisdiction.selector
        );

        vm.prank(admin);
        complianceManager.setJurisdiction("US", true);
    }

    // ------------------------------------------------
    // LASTRO
    // ------------------------------------------------

    function testRevertInvalidBackingAttestation() public {
        vm.prank(admin);
        backingRegistry.revokeAttestation();

        vm.expectRevert(
            ComplianceManager.AssetNotBacked.selector
        );

        complianceManager.validateTransfer(
            sender,
            recipient,
            10,
            50,
            20
        );
    }

    // ------------------------------------------------
    // CARÊNCIA
    // ------------------------------------------------

    function testRevertInsufficientUnlockedBalance() public {
        vm.expectRevert(
            ComplianceManager.InsufficientUnlockedBalance.selector
        );

        complianceManager.validateTransfer(
            sender,
            recipient,
            50,
            30,
            20
        );
    }

    // ------------------------------------------------
    // CONCENTRAÇÃO
    // ------------------------------------------------

    function testTransferAtExactConcentrationLimit() public {
        bool result = complianceManager.validateTransfer(
            sender,
            recipient,
            80,
            80,
            20
        );

        assertTrue(result);
    }

    function testRevertConcentrationLimitExceeded() public {
        vm.expectRevert(
            ComplianceManager.ConcentrationLimitExceeded.selector
        );

        complianceManager.validateTransfer(
            sender,
            recipient,
            81,
            81,
            20
        );
    }

    function testRevertAmountAboveConcentrationLimit() public {
        vm.expectRevert(
            ComplianceManager.ConcentrationLimitExceeded.selector
        );

        complianceManager.validateTransfer(
            sender,
            recipient,
            101,
            101,
            0
        );
    }

    // ------------------------------------------------
    // POLÍTICAS
    // ------------------------------------------------

    function testAdminCanUpdateConcentration() public {
        vm.prank(admin);
        complianceManager.setMaxConcentration(150);

        assertEq(complianceManager.maxConcentration(), 150);
    }

    function testRevertInvalidConcentration() public {
        vm.expectRevert(ComplianceManager.InvalidPolicy.selector);

        vm.prank(admin);
        complianceManager.setMaxConcentration(0);
    }

    function testAdminCanUpdateHoldingPeriod() public {
        vm.prank(admin);
        complianceManager.setHoldingPeriod(60 days);

        assertEq(complianceManager.holdingPeriod(), 60 days);
    }

    function testRevertInvalidHoldingPeriod() public {
        vm.expectRevert(ComplianceManager.InvalidPolicy.selector);

        vm.prank(admin);
        complianceManager.setHoldingPeriod(0);
    }

    function testRevertUnauthorizedPolicyUpdate() public {
        vm.expectRevert();

        vm.prank(unauthorized);
        complianceManager.setMaxConcentration(150);
    }
}
