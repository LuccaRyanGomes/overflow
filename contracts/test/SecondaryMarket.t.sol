// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Test} from "forge-std/Test.sol";

import {IdentityRegistry} from "../src/IdentityRegistry.sol";
import {BackingRegistry} from "../src/BackingRegistry.sol";
import {ComplianceManager} from "../src/ComplianceManager.sol";
import {RegulatedToken} from "../src/RegulatedToken.sol";
import {SecondaryMarket} from "../src/SecondaryMarket.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

/// @title SecondaryMarketTest
/// @notice Covers offer lifecycle, token reservations, compliance, and fee settlement.
contract SecondaryMarketTest is Test {
    IdentityRegistry identityRegistry;
    BackingRegistry backingRegistry;
    ComplianceManager complianceManager;
    RegulatedToken token;
    SecondaryMarket market;

    address admin = address(1);
    address alice = address(2);
    address bob = address(3);
    address feeRecipient = address(4);

    uint256 constant HOLDING_PERIOD = 30 days;
    uint256 constant OFFER_AMOUNT = 20;
    uint256 constant OFFER_PRICE = 0.1 ether;

    function setUp() public {
        vm.startPrank(admin);

        identityRegistry = new IdentityRegistry(admin);

        backingRegistry = new BackingRegistry(admin);

        complianceManager = new ComplianceManager(
            admin,
            address(identityRegistry),
            address(backingRegistry),
            100,
            HOLDING_PERIOD
        );

        token = new RegulatedToken(
            admin,
            "Regulated Asset",
            "RAT",
            address(complianceManager)
        );

        market = new SecondaryMarket(
            admin,
            address(token),
            feeRecipient
        );
        
        token.grantRole(
            token.MARKET_ROLE(),
            address(market)
        );

        // Aprova as carteiras.
        identityRegistry.approveIdentity(alice, true);
        identityRegistry.approveIdentity(bob, true);

        // Registra lastro suficiente para a oferta máxima.
        backingRegistry.registerAttestation(1000, 365 days);

        // Alice recebe 100 cotas.
        token.mint(alice, 100);

        vm.stopPrank();

        // Alice precisa esperar a carência.
        vm.warp(block.timestamp + HOLDING_PERIOD);

        // Alice autoriza o mercado a movimentar suas cotas.
        vm.prank(alice);
        token.approve(address(market), type(uint256).max);

        // Bob recebe ETH para comprar.
        vm.deal(bob, 1 ether);
    }

    function _createOffer() internal returns (uint256 offerId) {
        vm.prank(alice);

        offerId = market.createOffer(
            OFFER_AMOUNT,
            OFFER_PRICE,
            block.timestamp + 1 days
        );
    }

    // ------------------------------------------------
    // CRIAR OFERTA
    // ------------------------------------------------

    function testCreateOffer() public {
        uint256 offerId = _createOffer();

        (
            address seller,
            uint256 amount,
            uint256 price,
            ,
            SecondaryMarket.OfferStatus status
        ) = market.offers(offerId);

        assertEq(seller, alice);
        assertEq(amount, OFFER_AMOUNT);
        assertEq(price, OFFER_PRICE);

        assertEq(
            uint256(status),
            uint256(SecondaryMarket.OfferStatus.Active)
        );

        assertEq(
            market.activeOfferedAmount(alice),
            OFFER_AMOUNT
        );
    }

    function testRevertCreateOfferWithZeroAmount() public {
        vm.prank(alice);

        vm.expectRevert(
            SecondaryMarket.InvalidAmount.selector
        );

        market.createOffer(
            0,
            OFFER_PRICE,
            block.timestamp + 1 days
        );
    }

    function testRevertCreateOfferWithZeroPrice() public {
        vm.prank(alice);

        vm.expectRevert(
            SecondaryMarket.InvalidPrice.selector
        );

        market.createOffer(
            OFFER_AMOUNT,
            0,
            block.timestamp + 1 days
        );
    }

    function testRevertCreateOfferWithExpiredDate() public {
        vm.prank(alice);

        vm.expectRevert(
            SecondaryMarket.InvalidExpiration.selector
        );

        market.createOffer(
            OFFER_AMOUNT,
            OFFER_PRICE,
            block.timestamp
        );
    }

    function testRevertCreateOfferWithoutUnlockedTokens() public {
        vm.prank(alice);

        vm.expectRevert(
            SecondaryMarket.InsufficientAvailableTokens.selector
        );

        market.createOffer(
            101,
            OFFER_PRICE,
            block.timestamp + 1 days
        );
    }

    // ------------------------------------------------
    // COMPRA
    // ------------------------------------------------

    function testAcceptOffer() public {
        uint256 offerId = _createOffer();

        vm.prank(bob);

        market.acceptOffer{value: OFFER_PRICE}(offerId);

        assertEq(token.balanceOf(alice), 80);
        assertEq(token.balanceOf(bob), 20);

        assertEq(
            market.pendingWithdrawals(alice),
            0.098 ether
        );

        assertEq(
            market.pendingWithdrawals(feeRecipient),
            0.002 ether
        );

        assertEq(
            market.activeOfferedAmount(alice),
            0
        );

        (
            ,
            ,
            ,
            ,
            SecondaryMarket.OfferStatus status
        ) = market.offers(offerId);

        assertEq(
            uint256(status),
            uint256(SecondaryMarket.OfferStatus.Sold)
        );
    }

    function testRevertAcceptOfferWithIncorrectPayment() public {
        uint256 offerId = _createOffer();

        vm.prank(bob);

        vm.expectRevert(
            SecondaryMarket.IncorrectPayment.selector
        );

        market.acceptOffer{value: 0.05 ether}(offerId);
    }

    function testRevertSellerCannotBuyOwnOffer() public {
        uint256 offerId = _createOffer();

        vm.deal(alice, 1 ether);

        vm.prank(alice);

        vm.expectRevert(
            SecondaryMarket.CannotBuyOwnOffer.selector
        );

        market.acceptOffer{value: OFFER_PRICE}(offerId);
    }

    function testRevertAcceptOfferTwice() public {
        uint256 offerId = _createOffer();

        vm.prank(bob);
        market.acceptOffer{value: OFFER_PRICE}(offerId);

        vm.prank(bob);

        vm.expectRevert(
            SecondaryMarket.OfferNotActive.selector
        );

        market.acceptOffer{value: OFFER_PRICE}(offerId);
    }

    
    function testRevertBuyerRevokedBeforeSettlement() public {
        uint256 offerId = _createOffer();

        // Bob é revogado depois da criação da oferta.
        vm.prank(admin);
        identityRegistry.revokeIdentity(bob);

        // Captura o estado antes da tentativa de liquidação.
        uint256 aliceBalanceBefore = token.balanceOf(alice);
        uint256 bobBalanceBefore = token.balanceOf(bob);
        uint256 reservedBefore = token.reservedBalance(alice);
        uint256 offeredBefore = market.activeOfferedAmount(alice);
        uint256 bobEthBefore = bob.balance;

        // A liquidação deve falhar especificamente pela
        // falta de aprovação do comprador.
        vm.prank(bob);
        vm.expectRevert(
            ComplianceManager.RecipientNotApproved.selector
        );
        market.acceptOffer{value: OFFER_PRICE}(offerId);

        // Os saldos de tokens devem permanecer inalterados.
        assertEq(token.balanceOf(alice), aliceBalanceBefore);
        assertEq(token.balanceOf(bob), bobBalanceBefore);

        // A reserva e a oferta devem permanecer intactas.
        assertEq(token.reservedBalance(alice), reservedBefore);
        assertEq(market.activeOfferedAmount(alice), offeredBefore);

        (,,,, SecondaryMarket.OfferStatus status) = market.offers(offerId);

        assertEq(
            uint256(status),
            uint256(SecondaryMarket.OfferStatus.Active)
        );

        // Nenhum pagamento pode ser registrado.
        assertEq(market.pendingWithdrawals(alice), 0);
        assertEq(market.pendingWithdrawals(feeRecipient), 0);

        // O comprador não pode perder ETH em uma operação revertida.
        assertEq(bob.balance, bobEthBefore);
    }


    // ------------------------------------------------
    // CANCELAMENTO
    // ------------------------------------------------

    function testCancelOffer() public {
        uint256 offerId = _createOffer();

        vm.prank(alice);
        market.cancelOffer(offerId);

        (
            ,
            ,
            ,
            ,
            SecondaryMarket.OfferStatus status
        ) = market.offers(offerId);

        assertEq(
            uint256(status),
            uint256(SecondaryMarket.OfferStatus.Cancelled)
        );

        assertEq(
            market.activeOfferedAmount(alice),
            0
        );
    }

    function testRevertAnotherWalletCancelsOffer() public {
        uint256 offerId = _createOffer();

        vm.prank(bob);

        vm.expectRevert(
            SecondaryMarket.UnauthorizedSeller.selector
        );

        market.cancelOffer(offerId);
    }

    // ------------------------------------------------
    // EXPIRAÇÃO
    // ------------------------------------------------

    function testExpireOffer() public {
        uint256 offerId = _createOffer();

        vm.warp(block.timestamp + 1 days);

        market.expireOffer(offerId);

        (
            ,
            ,
            ,
            ,
            SecondaryMarket.OfferStatus status
        ) = market.offers(offerId);

        assertEq(
            uint256(status),
            uint256(SecondaryMarket.OfferStatus.Expired)
        );

        assertEq(
            market.activeOfferedAmount(alice),
            0
        );
    }

    function testRevertExpireOfferBeforeExpiration() public {
        uint256 offerId = _createOffer();

        vm.expectRevert(
            SecondaryMarket.OfferNotExpired.selector
        );

        market.expireOffer(offerId);
    }

    function testRevertBuyExpiredOffer() public {
        uint256 offerId = _createOffer();

        vm.warp(block.timestamp + 1 days);

        vm.prank(bob);

        vm.expectRevert(
            SecondaryMarket.OfferExpired.selector
        );

        market.acceptOffer{value: OFFER_PRICE}(offerId);
    }

    // ------------------------------------------------
    // SAQUE
    // ------------------------------------------------

    function testSellerCanWithdrawPayment() public {
        uint256 offerId = _createOffer();

        vm.prank(bob);
        market.acceptOffer{value: OFFER_PRICE}(offerId);

        uint256 aliceBalanceBefore = alice.balance;

        vm.prank(alice);
        market.withdraw();

        assertEq(
            alice.balance - aliceBalanceBefore,
            0.098 ether
        );

        assertEq(
            market.pendingWithdrawals(alice),
            0
        );
    }

    function testRevertTransferReservedTokens() public {
        vm.prank(alice);

        market.createOffer(
            80,
            OFFER_PRICE,
            block.timestamp + 1 days
        );

        vm.prank(alice);

        vm.expectRevert();

        token.transfer(bob, 21);

        assertEq(token.balanceOf(alice), 100);
        assertEq(token.balanceOf(bob), 0);
        assertEq(token.reservedBalance(alice), 80);
    }

    function testMultipleOffersCannotExceedAvailableBalance() public {
        vm.startPrank(alice);

        market.createOffer(
            60,
            OFFER_PRICE,
            block.timestamp + 1 days
        );

        market.createOffer(
            40,
            OFFER_PRICE,
            block.timestamp + 1 days
        );

        assertEq(token.reservedBalance(alice), 100);

        vm.expectRevert();
        market.createOffer(
            1,
            OFFER_PRICE,
            block.timestamp + 1 days
        );

        assertEq(token.reservedBalance(alice), 100);

        vm.stopPrank();
    }

    function testCancelledOfferReleasesTokensForNewOffer() public {
        vm.startPrank(alice);

        market.createOffer(
            80,
            OFFER_PRICE,
            block.timestamp + 1 days
        );

        assertEq(token.reservedBalance(alice), 80);

        market.cancelOffer(1);

        assertEq(token.reservedBalance(alice), 0);

        market.createOffer(
            100,
            OFFER_PRICE,
            block.timestamp + 1 days
        );

        assertEq(token.reservedBalance(alice), 100);

        vm.stopPrank();
    }

    function testExpiredOfferReleasesTokensForNewOffer() public {
        vm.startPrank(alice);

        market.createOffer(
            80,
            OFFER_PRICE,
            block.timestamp + 1 days
        );

        assertEq(token.reservedBalance(alice), 80);

        vm.warp(block.timestamp + 1 days);

        market.expireOffer(1);

        assertEq(token.reservedBalance(alice), 0);

        market.createOffer(
            100,
            OFFER_PRICE,
            block.timestamp + 1 days
        );

        assertEq(token.reservedBalance(alice), 100);

        vm.stopPrank();
    }

    
    function testRevertSellerRevokedBeforeSettlement() public {
        vm.prank(alice);
        uint256 offerId = market.createOffer(
            20,
            OFFER_PRICE,
            block.timestamp + 1 days
        );

        // Alice é revogada depois de criar a oferta.
        vm.prank(admin);
        identityRegistry.revokeIdentity(alice);

        // Captura o estado antes da liquidação.
        uint256 aliceBalanceBefore = token.balanceOf(alice);
        uint256 bobBalanceBefore = token.balanceOf(bob);
        uint256 reservedBefore = token.reservedBalance(alice);
        uint256 offeredBefore = market.activeOfferedAmount(alice);
        uint256 bobEthBefore = bob.balance;

        vm.prank(bob);
        vm.expectRevert(
            ComplianceManager.SenderNotApproved.selector
        );
        market.acceptOffer{value: OFFER_PRICE}(offerId);

        // Saldos de tokens permanecem inalterados.
        assertEq(token.balanceOf(alice), aliceBalanceBefore);
        assertEq(token.balanceOf(bob), bobBalanceBefore);

        // Reserva e oferta continuam intactas.
        assertEq(token.reservedBalance(alice), reservedBefore);
        assertEq(market.activeOfferedAmount(alice), offeredBefore);

        (,,,, SecondaryMarket.OfferStatus status) = market.offers(offerId);

        assertEq(
            uint256(status),
            uint256(SecondaryMarket.OfferStatus.Active)
        );

        // Nenhum pagamento foi registrado.
        assertEq(market.pendingWithdrawals(alice), 0);
        assertEq(market.pendingWithdrawals(feeRecipient), 0);

        // Bob não perde ETH.
        assertEq(bob.balance, bobEthBefore);
    }


    function testRevertAcceptOfferAtExactExpiration() public {
        vm.prank(alice);
        market.createOffer(
            20,
            OFFER_PRICE,
            block.timestamp + 1 days
        );

        vm.warp(block.timestamp + 1 days);

        vm.prank(bob);
        vm.expectRevert();
        market.acceptOffer{value: OFFER_PRICE}(1);

        assertEq(token.balanceOf(alice), 100);
        assertEq(token.balanceOf(bob), 0);
        assertEq(token.reservedBalance(alice), 20);
    }

    function testMarketFeeIsCorrectlyDistributed() public {
        vm.prank(alice);
        market.createOffer(
            20,
            OFFER_PRICE,
            block.timestamp + 1 days
        );

        vm.prank(bob);
        market.acceptOffer{value: OFFER_PRICE}(1);

        uint256 expectedFee = (OFFER_PRICE * 200) / 10_000;
        uint256 expectedSellerPayment = OFFER_PRICE - expectedFee;

        assertEq(market.pendingWithdrawals(alice), expectedSellerPayment);
        assertEq(market.pendingWithdrawals(feeRecipient), expectedFee);
    }

    function testFeeRecipientCanWithdrawFees() public {
        vm.prank(alice);
        market.createOffer(
            20,
            OFFER_PRICE,
            block.timestamp + 1 days
        );

        vm.prank(bob);
        market.acceptOffer{value: OFFER_PRICE}(1);

        uint256 expectedFee = (OFFER_PRICE * 200) / 10_000;

        uint256 feeRecipientBalanceBefore = feeRecipient.balance;

        vm.prank(feeRecipient);
        market.withdraw();

        assertEq(
            feeRecipient.balance,
            feeRecipientBalanceBefore + expectedFee
        );

        assertEq(market.pendingWithdrawals(feeRecipient), 0);
    }

    function testAdminCanSetMaximumFee() public {
        vm.prank(admin);
        market.setFeeBps(1000);

        assertEq(market.feeBps(), 1000);
    }

    function testRevertFeeAboveMaximum() public {
        vm.prank(admin);
        vm.expectRevert();
        market.setFeeBps(1001);
    }

    function testRevertUnauthorizedFeeUpdate() public {
        vm.prank(alice);
        vm.expectRevert();
        market.setFeeBps(500);
    }

    function testRevertFeeRecipientIsMarketContract() public {
        vm.prank(admin);
        vm.expectRevert();
        market.setFeeRecipient(address(market));
    }

    function testRevertZeroFeeRecipient() public {
        vm.prank(admin);
        vm.expectRevert();
        market.setFeeRecipient(address(0));
    }

    function testFeeCalculationWithLargePrice() public {
        uint256 largePrice = type(uint128).max;

        vm.deal(alice, 0);
        vm.deal(bob, largePrice);

        vm.prank(alice);
        uint256 offerId = market.createOffer(
            20,
            largePrice,
            block.timestamp + 1 days
        );

        vm.prank(bob);
        market.acceptOffer{value: largePrice}(offerId);

        uint256 expectedFee = Math.mulDiv(
            largePrice,
            market.feeBps(),
            market.BPS()
        );

        assertEq(market.pendingWithdrawals(feeRecipient), expectedFee);
        assertEq(
            market.pendingWithdrawals(alice),
            largePrice - expectedFee
        );
    }

    function testRevertDeployWithNonContractTokenAddress() public {
        vm.expectRevert(SecondaryMarket.InvalidAddress.selector);

        new SecondaryMarket(
            admin,
            address(999),
            feeRecipient
        );
    }

    function testRevertDeployWithSelfAsFeeRecipient() public {
        SecondaryMarketDeployer deployer = new SecondaryMarketDeployer();

        vm.expectRevert(SecondaryMarket.InvalidAddress.selector);

        deployer.deployWithSelfAsFeeRecipient(
            admin,
            address(token)
        );
    }
}
contract SecondaryMarketDeployer is Test {
    function deployWithSelfAsFeeRecipient(
        address admin,
        address tokenAddress
    ) external returns (SecondaryMarket) {
        address predictedMarketAddress = vm.computeCreateAddress(
            address(this),
            vm.getNonce(address(this))
        );

        return new SecondaryMarket(
            admin,
            tokenAddress,
            predictedMarketAddress
        );
    }
}
