
 // SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Test} from "forge-std/Test.sol";
import {IdentityRegistry} from "../src/IdentityRegistry.sol";
import {BackingRegistry} from "../src/BackingRegistry.sol";
import {ComplianceManager} from "../src/ComplianceManager.sol";
import {RegulatedToken} from "../src/RegulatedToken.sol";
import {IERC20Errors} from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";

/// @title RegulatedTokenTest
/// @notice Covers supply limits, identity checks, transfer rules, and token lockups.
contract RegulatedTokenTest is Test {
    IdentityRegistry identityRegistry;
    BackingRegistry backingRegistry;
    ComplianceManager complianceManager;
    RegulatedToken token;

    address admin = address(1);
    address alice = address(2);
    address bob = address(3);
    address spender = address(4);
    address unauthorized = address(5);

    uint256 constant MAX_SUPPLY = 1000;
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

        token = new RegulatedToken(
            admin,
            "Overflow Token",
            "OVF",
            address(complianceManager)
        );

        token.grantRole(token.MARKET_ROLE(), admin);

        backingRegistry.registerAttestation(
            MAX_SUPPLY,
            365 days
        );

        identityRegistry.approveIdentity(alice, true);
        identityRegistry.approveIdentity(bob, true);

        token.mint(alice, 100);

        vm.stopPrank();
    }

    // -----------------------------------------------
    // MINT
    // -----------------------------------------------

    function testMintCreatesTokens() public view {
        assertEq(token.balanceOf(alice), 100);
        assertEq(token.totalSupply(), 100);
    }

    function testMintCreatesLockedLot() public view {
        assertEq(token.unlockedBalanceOf(alice), 0);
        assertEq(token.getLotCount(alice), 1);

        (uint256 amount, uint256 unlockAt) =
            token.getLot(alice, 0);

        assertEq(amount, 100);
        assertEq(unlockAt, block.timestamp + HOLDING_PERIOD);
    }

    function testRevertMintByUnauthorizedAddress() public {
        vm.expectRevert();
        vm.prank(unauthorized);
        token.mint(bob, 10);
    }

    function testRevertMintToUnapprovedWallet() public {
        vm.expectRevert(
            RegulatedToken.RecipientNotApproved.selector
        );

        vm.prank(admin);
        token.mint(unauthorized, 10);
    }

    function testRevertMintAboveMaximumSupply() public {
        vm.expectRevert(
            RegulatedToken.MaximumSupplyExceeded.selector
        );

        vm.prank(admin);
        token.mint(bob, 901);
    }

    function testRevertMintWithoutSufficientBacking() public {
        vm.prank(admin);
        backingRegistry.registerAttestation(100, 365 days);

        vm.expectRevert(
            RegulatedToken.AssetNotBacked.selector
        );

        vm.prank(admin);
        token.mint(bob, 1);
    }

    function testCustodyShortfallStopsMintingButAllowsTransfers() public {
        vm.prank(admin);
        backingRegistry.registerAttestation(99, 365 days);

        vm.expectRevert(RegulatedToken.AssetNotBacked.selector);
        vm.prank(admin);
        token.mint(bob, 1);

        vm.warp(block.timestamp + HOLDING_PERIOD);
        vm.prank(alice);
        token.transfer(bob, 1);

        assertEq(token.balanceOf(alice), 99);
        assertEq(token.balanceOf(bob), 1);
        assertEq(token.totalSupply(), 100);
    }

    function testRevertMintAboveConcentrationLimit() public {
        vm.startPrank(admin);

        token.mint(bob, 100);

        vm.expectRevert(
            RegulatedToken.ConcentrationLimitExceeded.selector
        );

        token.mint(bob, 1);

        vm.stopPrank();
    }

    function testRevertMintToRevokedWallet() public {
        vm.prank(admin);
        identityRegistry.revokeIdentity(bob);

        vm.expectRevert(
            RegulatedToken.RecipientNotApproved.selector
        );

        vm.prank(admin);
        token.mint(bob, 10);
    }

    // -----------------------------------------------
    // HOLDING PERIOD
    // -----------------------------------------------

    function testRevertTransferBeforeHoldingPeriod() public {
        vm.expectRevert(
            ComplianceManager.InsufficientUnlockedBalance.selector
        );

        vm.prank(alice);
        token.transfer(bob, 10);
    }

    function testTransferAfterHoldingPeriod() public {
        vm.warp(block.timestamp + HOLDING_PERIOD);

        vm.prank(alice);
        token.transfer(bob, 50);

        assertEq(token.balanceOf(alice), 50);
        assertEq(token.balanceOf(bob), 50);
    }

    function testReceivedTokensStartNewHoldingPeriod() public {
        vm.warp(block.timestamp + HOLDING_PERIOD);

        vm.prank(alice);
        token.transfer(bob, 40);

        assertEq(token.unlockedBalanceOf(bob), 0);
        assertEq(token.getLotCount(bob), 1);

        vm.warp(block.timestamp + HOLDING_PERIOD);

        assertEq(token.unlockedBalanceOf(bob), 40);
    }

    function testNewMintCreatesSeparateHoldingPeriod() public {
        vm.warp(block.timestamp + HOLDING_PERIOD);

        vm.startPrank(alice);
        token.transfer(bob, 40);
        vm.stopPrank();

        vm.prank(admin);
        token.mint(alice, 20);

        assertEq(token.balanceOf(alice), 80);
        assertEq(token.unlockedBalanceOf(alice), 60);
    }

    function testTransferConsumesUnlockedLotsFirst() public {
    // Libera o lote inicial de 100 tokens.
    vm.warp(block.timestamp + HOLDING_PERIOD);

    // Alice transfere 80 tokens para Bob.
    vm.prank(alice);
    token.transfer(bob, 80);

    // Alice agora possui 20 tokens.
    assertEq(token.balanceOf(alice), 20);

    // Alice recebe mais 20 tokens.
    // Os novos tokens ficam bloqueados por 30 dias.
    vm.prank(admin);
    token.mint(alice, 20);

    assertEq(token.balanceOf(alice), 40);
        assertEq(token.unlockedBalanceOf(alice), 20);

        // Alice transfere os 20 tokens liberados.
        vm.prank(alice);
        token.transfer(bob, 20);

        // Restam apenas os 20 tokens bloqueados.
        assertEq(token.balanceOf(alice), 20);
        assertEq(token.unlockedBalanceOf(alice), 0);

        assertEq(token.getLotCount(alice), 1);

        (uint256 remainingAmount,) = token.getLot(alice, 0);

        assertEq(remainingAmount, 20);
    }
    
    function testMultipleLotsRespectReservations() public {
    address charlie = address(6);

    vm.prank(admin);
    identityRegistry.approveIdentity(charlie, true);

    // Libera os 100 tokens iniciais de Alice.
    vm.warp(block.timestamp + HOLDING_PERIOD);

    // Alice transfere 20 tokens para Bob.
    vm.prank(alice);
    token.transfer(bob, 20);

    // Bob cumpre a carência dos tokens recebidos.
    vm.warp(block.timestamp + HOLDING_PERIOD);

    // Bob devolve os 20 tokens para Alice.
    // Alice recebe um novo lote com outra carência.
    vm.prank(bob);
    token.transfer(alice, 20);

    assertEq(token.balanceOf(alice), 100);
    assertEq(token.unlockedBalanceOf(alice), 80);

    // Alice agora possui dois lotes:
    // 80 desbloqueados e 20 bloqueados.

    // O mercado reserva 15 tokens.
    vm.prank(admin);
    token.reserve(alice, 15);

    assertEq(token.reservedBalance(alice), 15);

    // Alice tenta transferir 66 tokens.
    // Só possui 65 disponíveis.
    vm.expectRevert(
        ComplianceManager.InsufficientUnlockedBalance.selector
    );

    vm.prank(alice);
    token.transfer(bob, 66);

    // A tentativa falhou sem alterar os saldos.
    assertEq(token.balanceOf(alice), 100);
    assertEq(token.balanceOf(bob), 0);
    assertEq(token.reservedBalance(alice), 15);

    // Alice transfere os 65 tokens disponíveis.
    vm.prank(alice);
    token.transfer(bob, 50);

    vm.prank(alice);
        token.transfer(charlie, 15);

        assertEq(token.balanceOf(alice), 35);
        assertEq(token.balanceOf(bob), 50);
        assertEq(token.balanceOf(charlie), 15);

        // Restam 15 desbloqueados, 20 bloqueados e 15 reservados.
        assertEq(token.unlockedBalanceOf(alice), 15);
        assertEq(token.reservedBalance(alice), 15);
        assertEq(token.getLotCount(alice), 2);
    }

    // -----------------------------------------------
    // TRANSFERFROM
    // -----------------------------------------------

    function testRevertTransferFromBeforeHoldingPeriod() public {
        vm.prank(alice);
        token.approve(spender, 50);

        vm.expectRevert(
            ComplianceManager.InsufficientUnlockedBalance.selector
        );

        vm.prank(spender);
        token.transferFrom(alice, bob, 50);
    }

    function testTransferFromAfterHoldingPeriod() public {
        vm.warp(block.timestamp + HOLDING_PERIOD);

        vm.prank(alice);
        token.approve(spender, 50);

        vm.prank(spender);
        token.transferFrom(alice, bob, 50);

        assertEq(token.balanceOf(alice), 50);
        assertEq(token.balanceOf(bob), 50);
    }

    // -----------------------------------------------
    // ELIGIBILITY
    // -----------------------------------------------

    function testRevertTransferFromRevokedSender() public {
        vm.warp(block.timestamp + HOLDING_PERIOD);

        vm.prank(alice);
        token.approve(spender, 50);

        vm.prank(admin);
        identityRegistry.revokeIdentity(alice);

        vm.expectRevert(
            ComplianceManager.SenderNotApproved.selector
        );

        vm.prank(spender);
        token.transferFrom(alice, bob, 50);
    }

    function testRevertTransferToRevokedRecipient() public {
        vm.warp(block.timestamp + HOLDING_PERIOD);

        vm.prank(admin);
        identityRegistry.revokeIdentity(bob);

        vm.expectRevert(
            ComplianceManager.RecipientNotApproved.selector
        );

        vm.prank(alice);
        token.transfer(bob, 10);
    }

    // -----------------------------------------------
    // BACKING
    // -----------------------------------------------

    function testRevertTransferAfterBackingExpiration() public {
        vm.warp(block.timestamp + 365 days + 1);

        vm.expectRevert(
            RegulatedToken.AssetNotBacked.selector
        );

        vm.prank(alice);
        token.transfer(bob, 10);
    }

    // -----------------------------------------------
    // CONCENTRATION
    // -----------------------------------------------

    function testRevertTransferAboveConcentrationLimit() public {
        vm.startPrank(admin);
        token.mint(bob, 100);
        vm.stopPrank();

        vm.warp(block.timestamp + HOLDING_PERIOD);

        vm.expectRevert(
            ComplianceManager.ConcentrationLimitExceeded.selector
        );

        vm.prank(alice);
        token.transfer(bob, 1);
    }

    // -----------------------------------------------
    // BURN
    // -----------------------------------------------

    function testRevertTransferToZeroAddress() public {
        vm.expectRevert(
            abi.encodeWithSelector(
                IERC20Errors.ERC20InvalidReceiver.selector,
                address(0)
            )
        );

        vm.prank(alice);
        token.transfer(address(0), 10);
    }

    function testRevertReserveLockedTokens() public {
        vm.prank(admin);
        vm.expectRevert(
            RegulatedToken.InsufficientAvailableBalance.selector
        );
        token.reserve(alice, 1);
    }

    function testTransferOnlyUsesUnreservedBalance() public {
        vm.warp(block.timestamp + HOLDING_PERIOD);

        // Reserva 80 dos 100 tokens desbloqueados.
        vm.prank(admin);
        token.reserve(alice, 80);

        // Alice não pode movimentar 21, pois só possui 20 disponíveis.
        vm.expectRevert(
            ComplianceManager.InsufficientUnlockedBalance.selector
        );
        vm.prank(alice);
        token.transfer(bob, 21);

        // A tentativa rejeitada não pode alterar os saldos ou a reserva.
        assertEq(token.balanceOf(alice), 100);
        assertEq(token.balanceOf(bob), 0);
        assertEq(token.reservedBalance(alice), 80);

        // Alice pode movimentar exatamente os 20 tokens disponíveis.
        vm.prank(alice);
        token.transfer(bob, 20);

        assertEq(token.balanceOf(alice), 80);
        assertEq(token.balanceOf(bob), 20);
        assertEq(token.reservedBalance(alice), 80);
    }


    function testConservesTotalSupplyAfterTransfer() public {
        // Aguarda o desbloqueio dos tokens de Alice.
        vm.warp(block.timestamp + HOLDING_PERIOD);

        uint256 supplyBefore = token.totalSupply();

        // Alice transfere 40 tokens para Bob.
        vm.prank(alice);
        token.transfer(bob, 40);

        // A soma dos saldos deve continuar igual à oferta total.
        uint256 totalBalances =
            token.balanceOf(alice) +
            token.balanceOf(bob);

        assertEq(totalBalances, token.totalSupply());
        assertEq(token.totalSupply(), supplyBefore);

        // Confirma os saldos esperados.
        assertEq(token.balanceOf(alice), 60);
        assertEq(token.balanceOf(bob), 40);
    }


    function testConservesTotalSupplyAfterTransferFrom() public {
        vm.warp(block.timestamp + HOLDING_PERIOD);

        uint256 supplyBefore = token.totalSupply();

        // Alice autoriza o spender a movimentar 40 tokens.
        vm.prank(alice);
        token.approve(spender, 40);

        // Spender transfere 40 tokens de Alice para Bob.
        vm.prank(spender);
        token.transferFrom(alice, bob, 40);

        // Soma dos saldos das carteiras do cenário.
        uint256 totalBalances =
            token.balanceOf(alice) +
            token.balanceOf(bob) +
            token.balanceOf(spender) +
            token.balanceOf(admin) +
            token.balanceOf(unauthorized);

        assertEq(totalBalances, token.totalSupply());
        assertEq(token.totalSupply(), supplyBefore);

        assertEq(token.balanceOf(alice), 60);
        assertEq(token.balanceOf(bob), 40);
    }

}
