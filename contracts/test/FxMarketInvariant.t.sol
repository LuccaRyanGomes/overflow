// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Test} from "forge-std/Test.sol";
import {StdInvariant} from "forge-std/StdInvariant.sol";
import {IdentityRegistry} from "../src/IdentityRegistry.sol";
import {PermissionedCurrency} from "../src/PermissionedCurrency.sol";
import {FxMarket} from "../src/FxMarket.sol";

/// @notice Drives valid and invalid market actions while tracking currency escrow.
contract FxMarketHandler is Test {
    uint256 private constant UNIT = 1e6;

    IdentityRegistry private immutable registry;
    PermissionedCurrency private immutable euro;
    PermissionedCurrency private immutable dollar;
    FxMarket private immutable market;
    address private immutable seller;
    address private immutable buyer;

    uint256 public expectedEuroEscrow;
    uint256 public expectedDollarEscrow;

    constructor(
        IdentityRegistry identityRegistry,
        PermissionedCurrency euroToken,
        PermissionedCurrency dollarToken,
        FxMarket fxMarket,
        address sellerWallet,
        address buyerWallet
    ) {
        registry = identityRegistry;
        euro = euroToken;
        dollar = dollarToken;
        market = fxMarket;
        seller = sellerWallet;
        buyer = buyerWallet;
    }

    function createOffer(uint256 amountSeed, uint256 expirySeed) external {
        uint256 amount = bound(amountSeed, UNIT, 50 * UNIT);
        uint256 expiresAt = block.timestamp + 1 + bound(expirySeed, 1, 30 days);

        vm.prank(seller);
        try market.createOffer(FxMarket.Currency.EUR, amount, 0, expiresAt) returns (uint256) {
            expectedEuroEscrow += amount;
        } catch {}
    }

    function propose(uint256 offerSeed, uint256 priceSeed) external {
        uint256 offerId = _pickId(offerSeed, market.nextOfferId());
        if (offerId == 0) return;

        (, FxMarket.Currency sellCurrency, uint256 amount,, uint256 expiresAt, FxMarket.OfferStatus status) =
            market.offers(offerId);
        if (status != FxMarket.OfferStatus.Active || block.timestamp >= expiresAt) return;

        uint256 screenValue = (amount * market.screenRate(sellCurrency, FxMarket.Currency.USD)) / 1e18;
        uint256 proposalBps = 1 + (priceSeed % 9_000);
        uint256 proposalAmount = (screenValue * proposalBps) / 10_000;
        if (proposalAmount == 0) return;

        vm.prank(buyer);
        try market.propose(offerId, FxMarket.Currency.USD, proposalAmount) returns (uint256) {
            expectedDollarEscrow += proposalAmount;
        } catch {}
    }

    function acceptProposal(uint256 proposalSeed) external {
        uint256 proposalId = _pickId(proposalSeed, market.nextProposalId());
        if (proposalId == 0) return;

        (uint256 offerId,,, uint256 quoteAmount, FxMarket.ProposalStatus proposalStatus) = market.proposals(proposalId);
        if (proposalStatus != FxMarket.ProposalStatus.Pending) return;

        (,, uint256 amount,,, FxMarket.OfferStatus offerStatus) = market.offers(offerId);
        if (offerStatus != FxMarket.OfferStatus.Active) return;

        vm.prank(seller);
        try market.acceptProposal(offerId, proposalId) {
            expectedEuroEscrow -= amount;
            expectedDollarEscrow -= quoteAmount;
        } catch {}
    }

    function cancelOffer(uint256 offerSeed) external {
        uint256 offerId = _pickId(offerSeed, market.nextOfferId());
        if (offerId == 0) return;

        (,, uint256 amount,,, FxMarket.OfferStatus status) = market.offers(offerId);
        if (status != FxMarket.OfferStatus.Active) return;

        vm.prank(seller);
        try market.cancelOffer(offerId) {
            expectedEuroEscrow -= amount;
        } catch {}
    }

    function expireOffer(uint256 offerSeed) external {
        uint256 offerId = _pickId(offerSeed, market.nextOfferId());
        if (offerId == 0) return;

        (,, uint256 amount,, uint256 expiresAt, FxMarket.OfferStatus status) = market.offers(offerId);
        if (status != FxMarket.OfferStatus.Active) return;
        if (expiresAt > block.timestamp) vm.warp(expiresAt);

        try market.expireOffer(offerId) {
            expectedEuroEscrow -= amount;
        } catch {}
    }

    function cancelProposal(uint256 proposalSeed) external {
        uint256 proposalId = _pickId(proposalSeed, market.nextProposalId());
        if (proposalId == 0) return;

        (,,, uint256 quoteAmount, FxMarket.ProposalStatus status) = market.proposals(proposalId);
        if (status != FxMarket.ProposalStatus.Pending) return;

        vm.prank(buyer);
        try market.cancelProposal(proposalId) {
            expectedDollarEscrow -= quoteAmount;
        } catch {}
    }

    function _pickId(uint256 seed, uint256 nextId) private pure returns (uint256) {
        if (nextId <= 1) return 0;
        return 1 + (seed % (nextId - 1));
    }
}

/// @title FxMarketInvariantTest
/// @notice Checks escrow accounting and token supply through randomized action sequences.
contract FxMarketInvariantTest is StdInvariant, Test {
    uint256 private constant UNIT = 1e6;

    IdentityRegistry private registry;
    PermissionedCurrency private euro;
    PermissionedCurrency private dollar;
    FxMarket private market;
    FxMarketHandler private handler;

    address private admin = address(1);
    address private seller = address(2);
    address private buyer = address(3);
    address private treasury = address(4);

    function setUp() public {
        vm.startPrank(admin);
        registry = new IdentityRegistry(admin);
        registry.approveIdentity(seller, "BR");
        registry.approveIdentity(buyer, "PT");
        registry.approveIdentity(treasury, "ES");

        euro = new PermissionedCurrency("Euro Token", "TEUR", admin, address(registry));
        PermissionedCurrency pound = new PermissionedCurrency("Pound Token", "TGBP", admin, address(registry));
        dollar = new PermissionedCurrency("Dollar Token", "TUSD", admin, address(registry));
        market =
            new FxMarket(admin, address(registry), address(euro), address(pound), address(dollar), treasury, 100, 50);
        registry.approveIdentity(address(market), "BR");
        market.setScreenRate(FxMarket.Currency.EUR, FxMarket.Currency.USD, 1.08e18);
        euro.mint(seller, 10_000 * UNIT);
        dollar.mint(buyer, 1_000_000 * UNIT);
        vm.stopPrank();

        vm.prank(seller);
        euro.approve(address(market), type(uint256).max);
        vm.prank(buyer);
        dollar.approve(address(market), type(uint256).max);

        handler = new FxMarketHandler(registry, euro, dollar, market, seller, buyer);
        targetContract(address(handler));
    }

    /// @dev The only expected escrow is attached to active offers and pending proposals.
    function invariant_escrowMatchesHandlerAccounting() public view {
        assertEq(euro.balanceOf(address(market)), handler.expectedEuroEscrow());
        assertEq(dollar.balanceOf(address(market)), handler.expectedDollarEscrow());
    }

    /// @dev Market actions may move currencies but cannot create or destroy token supply.
    function invariant_currencySupplyRemainsConserved() public view {
        assertEq(euro.balanceOf(seller) + euro.balanceOf(buyer) + euro.balanceOf(address(market)), euro.totalSupply());
        assertEq(
            dollar.balanceOf(seller) + dollar.balanceOf(buyer) + dollar.balanceOf(treasury)
                + dollar.balanceOf(address(market)),
            dollar.totalSupply()
        );
    }
}

