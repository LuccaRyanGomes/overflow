// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Test} from "forge-std/Test.sol";
import {IdentityRegistry} from "../src/IdentityRegistry.sol";
import {PermissionedCurrency} from "../src/PermissionedCurrency.sol";
import {FxMarket} from "../src/FxMarket.sol";

/// @title FxMarketTest
/// @notice Covers offer escrow, bid settlement, exchange pricing, and wallet eligibility.
contract FxMarketTest is Test {
    uint256 private constant UNIT = 1e6;
    uint256 private constant RATE = 1.08e18;

    IdentityRegistry private registry;
    PermissionedCurrency private eur;
    PermissionedCurrency private gbp;
    PermissionedCurrency private usd;
    FxMarket private market;

    address private admin = address(1);
    address private seller = address(2);
    address private buyer = address(3);
    address private treasury = address(4);
    address private outsider = address(5);

    function setUp() public {
        vm.startPrank(admin);
        registry = new IdentityRegistry(admin);
        registry.approveIdentity(seller, true);
        registry.approveIdentity(buyer, true);
        registry.approveIdentity(treasury, true);

        eur = new PermissionedCurrency("Euro Token", "TEUR", admin, address(registry));
        gbp = new PermissionedCurrency("Pound Token", "TGBP", admin, address(registry));
        usd = new PermissionedCurrency("Dollar Token", "TUSD", admin, address(registry));

        market = new FxMarket(admin, address(registry), address(eur), address(gbp), address(usd), treasury, 100, 50);
        registry.approveIdentity(address(market), true);

        market.setScreenRate(FxMarket.Currency.EUR, FxMarket.Currency.USD, RATE);
        market.setScreenRate(FxMarket.Currency.EUR, FxMarket.Currency.GBP, 0.86e18);

        eur.mint(seller, 100 * UNIT);
        gbp.mint(buyer, 100 * UNIT);
        usd.mint(buyer, 100 * UNIT);
        vm.stopPrank();

        vm.prank(seller);
        eur.approve(address(market), type(uint256).max);
        vm.prank(buyer);
        usd.approve(address(market), type(uint256).max);
        vm.prank(buyer);
        gbp.approve(address(market), type(uint256).max);
    }

    function _createOffer(uint256 maturesAt) private returns (uint256 offerId) {
        vm.prank(seller);
        offerId = market.createOffer(FxMarket.Currency.EUR, 30 * UNIT, maturesAt, block.timestamp + 10 days);
    }

    function _makeProposal(uint256 offerId, uint256 quoteAmount) private returns (uint256 proposalId) {
        vm.prank(buyer);
        proposalId = market.propose(offerId, FxMarket.Currency.USD, quoteAmount);
    }

    function testProposalSettlementChargesSpreadAndEarlyExitPenalty() public {
        uint256 offerId = _createOffer(block.timestamp + 30 days);
        uint256 proposalId = _makeProposal(offerId, 31_500_000);

        FxMarket.SettlementQuote memory quote = market.quoteSettlement(offerId, proposalId);
        assertEq(quote.screenValue, 32_400_000);
        assertEq(quote.spread, 315_000);
        assertEq(quote.earlyExitPenalty, 157_500);
        assertEq(quote.sellerProceeds, 31_027_500);

        vm.prank(seller);
        market.acceptProposal(offerId, proposalId);

        assertEq(eur.balanceOf(buyer), 30 * UNIT);
        assertEq(usd.balanceOf(seller), 31_027_500);
        assertEq(usd.balanceOf(treasury), 472_500);
        assertEq(usd.balanceOf(address(market)), 0);
    }

    function testQuoteOfferPreviewsSettlementBeforeProposal() public {
        uint256 offerId = _createOffer(block.timestamp + 30 days);

        FxMarket.SettlementQuote memory quote = market.quoteOffer(offerId, FxMarket.Currency.USD, 31_500_000);

        assertEq(quote.screenValue, 32_400_000);
        assertEq(quote.spread, 315_000);
        assertEq(quote.earlyExitPenalty, 157_500);
        assertEq(quote.sellerProceeds, 31_027_500);
    }

    function testFuzz_QuoteAccountsForEveryCharge(uint256 proposalBps) public {
        uint256 offerId = _createOffer(block.timestamp + 30 days);
        uint256 screenValue = 32_400_000;
        uint256 boundedBps = bound(proposalBps, 1_000, 9_900);
        uint256 proposalAmount = (screenValue * boundedBps) / 10_000;

        FxMarket.SettlementQuote memory quote = market.quoteOffer(offerId, FxMarket.Currency.USD, proposalAmount);

        assertLt(proposalAmount, screenValue);
        assertEq(quote.sellerProceeds + quote.spread + quote.earlyExitPenalty, proposalAmount);
    }

    function testMaturedOfferHasNoEarlyExitPenalty() public {
        uint256 maturesAt = block.timestamp + 2 days;
        uint256 offerId = _createOffer(maturesAt);
        uint256 proposalId = _makeProposal(offerId, 31_500_000);

        vm.warp(maturesAt);
        FxMarket.SettlementQuote memory quote = market.quoteSettlement(offerId, proposalId);
        assertEq(quote.earlyExitPenalty, 0);
        assertEq(quote.sellerProceeds, 31_185_000);
    }

    function testEuroOfferCanBePricedInPounds() public {
        uint256 offerId = _createOffer(0);

        vm.prank(buyer);
        uint256 proposalId = market.propose(offerId, FxMarket.Currency.GBP, 25 * UNIT);

        vm.prank(seller);
        market.acceptProposal(offerId, proposalId);

        assertEq(eur.balanceOf(buyer), 30 * UNIT);
        assertEq(gbp.balanceOf(seller), 24_750_000);
        assertEq(gbp.balanceOf(treasury), 250_000);
    }

    function testProposalAtOrAboveScreenRateReverts() public {
        uint256 offerId = _createOffer(0);

        vm.expectRevert(FxMarket.ProposalNotBelowScreenPrice.selector);
        vm.prank(buyer);
        market.propose(offerId, FxMarket.Currency.USD, 32_400_000);
    }

    function testRevokedBuyerCannotSettleAndEscrowRemains() public {
        uint256 offerId = _createOffer(0);
        uint256 proposalId = _makeProposal(offerId, 31_500_000);

        vm.prank(admin);
        registry.revokeIdentity(buyer);

        vm.expectRevert(FxMarket.WalletNotApproved.selector);
        vm.prank(seller);
        market.acceptProposal(offerId, proposalId);

        (,,,,, FxMarket.OfferStatus offerStatus) = market.offers(offerId);
        (,,,, FxMarket.ProposalStatus proposalStatus) = market.proposals(proposalId);
        assertEq(uint256(offerStatus), uint256(FxMarket.OfferStatus.Active));
        assertEq(uint256(proposalStatus), uint256(FxMarket.ProposalStatus.Pending));
        assertEq(usd.balanceOf(address(market)), 31_500_000);
        assertEq(eur.balanceOf(address(market)), 30 * UNIT);
    }

    function testRevokedSellerCannotSettleAndEscrowRemains() public {
        uint256 offerId = _createOffer(0);
        uint256 proposalId = _makeProposal(offerId, 31_500_000);

        vm.prank(admin);
        registry.revokeIdentity(seller);

        vm.expectRevert(FxMarket.WalletNotApproved.selector);
        vm.prank(seller);
        market.acceptProposal(offerId, proposalId);

        (,,,,, FxMarket.OfferStatus offerStatus) = market.offers(offerId);
        (,,,, FxMarket.ProposalStatus proposalStatus) = market.proposals(proposalId);
        assertEq(uint256(offerStatus), uint256(FxMarket.OfferStatus.Active));
        assertEq(uint256(proposalStatus), uint256(FxMarket.ProposalStatus.Pending));
        assertEq(usd.balanceOf(address(market)), 31_500_000);
        assertEq(eur.balanceOf(address(market)), 30 * UNIT);
    }

    function testOnlySellerCanAcceptProposal() public {
        uint256 offerId = _createOffer(0);
        uint256 proposalId = _makeProposal(offerId, 31_500_000);

        vm.expectRevert(FxMarket.NotOfferSeller.selector);
        vm.prank(buyer);
        market.acceptProposal(offerId, proposalId);
    }

    function testOfferAndProposalCanBeCancelledAndRefunded() public {
        uint256 offerId = _createOffer(0);
        uint256 proposalId = _makeProposal(offerId, 31_500_000);

        vm.prank(seller);
        market.cancelOffer(offerId);
        vm.prank(buyer);
        market.cancelProposal(proposalId);

        assertEq(eur.balanceOf(seller), 100 * UNIT);
        assertEq(usd.balanceOf(buyer), 100 * UNIT);
        assertEq(eur.balanceOf(address(market)), 0);
        assertEq(usd.balanceOf(address(market)), 0);
    }

    function testExpiredOfferReturnsEscrow() public {
        uint256 offerId = _createOffer(0);
        vm.warp(block.timestamp + 10 days);

        market.expireOffer(offerId);
        assertEq(eur.balanceOf(seller), 100 * UNIT);
        assertEq(eur.balanceOf(address(market)), 0);
    }

    function testWalletMustBeApprovedToCreateOffer() public {
        vm.expectRevert(FxMarket.WalletNotApproved.selector);
        vm.prank(outsider);
        market.createOffer(FxMarket.Currency.EUR, 1, 0, block.timestamp + 1 days);
    }

    function testRateChangeIsRecheckedAtAcceptance() public {
        uint256 offerId = _createOffer(0);
        uint256 proposalId = _makeProposal(offerId, 31_500_000);

        vm.prank(admin);
        market.setScreenRate(FxMarket.Currency.EUR, FxMarket.Currency.USD, 1.0e18);

        vm.expectRevert(FxMarket.ProposalNotBelowScreenPrice.selector);
        vm.prank(seller);
        market.acceptProposal(offerId, proposalId);

        assertEq(eur.balanceOf(buyer), 0);
        assertEq(usd.balanceOf(seller), 0);
    }
}
