// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

import {IdentityRegistry} from "./IdentityRegistry.sol";

/// @title FxMarket
/// @notice Matches approved wallets trading fictional EUR, GBP, and USD tokens.
contract FxMarket is AccessControl, ReentrancyGuard {
    using SafeERC20 for IERC20;

    uint256 public constant BPS = 10_000;
    uint256 public constant RATE_SCALE = 1e18;
    uint256 public constant MAX_FEE_BPS = 1_000;

    bytes32 public constant MARKET_ADMIN_ROLE = keccak256("MARKET_ADMIN_ROLE");

    enum Currency {
        EUR,
        GBP,
        USD
    }

    enum OfferStatus {
        Active,
        Sold,
        Cancelled,
        Expired
    }

    enum ProposalStatus {
        Pending,
        Accepted,
        Cancelled
    }

    struct Offer {
        address seller;
        Currency sellCurrency;
        uint256 amount;
        uint256 maturesAt;
        uint256 expiresAt;
        OfferStatus status;
    }

    struct Proposal {
        uint256 offerId;
        address buyer;
        Currency quoteCurrency;
        uint256 quoteAmount;
        ProposalStatus status;
    }

    struct SettlementQuote {
        uint256 screenValue;
        uint256 spread;
        uint256 earlyExitPenalty;
        uint256 sellerProceeds;
    }

    IdentityRegistry public immutable identityRegistry;
    address public immutable feeRecipient;
    uint256 public spreadBps;
    uint256 public earlyExitPenaltyBps;
    uint256 public nextOfferId = 1;
    uint256 public nextProposalId = 1;

    mapping(Currency => IERC20) public currencyTokens;
    mapping(Currency => mapping(Currency => uint256)) public screenRate;
    mapping(uint256 => Offer) public offers;
    mapping(uint256 => Proposal) public proposals;

    error InvalidAddress();
    error InvalidAmount();
    error InvalidExpiration();
    error InvalidCurrencies();
    error InvalidRate();
    error InvalidFee();
    error WalletNotApproved();
    error OfferNotActive();
    error OfferExpired();
    error OfferNotExpired();
    error NotOfferSeller();
    error NotProposalBuyer();
    error CannotBuyOwnOffer();
    error RateUnavailable();
    error ProposalNotBelowScreenPrice();
    error ProposalNotPending();
    error ProposalForDifferentOffer();
    error NoSellerProceeds();

    event ScreenRateUpdated(Currency indexed sellCurrency, Currency indexed quoteCurrency, uint256 rate);
    event FeesUpdated(uint256 spreadBps, uint256 earlyExitPenaltyBps);
    event OfferCreated(
        uint256 indexed offerId,
        address indexed seller,
        Currency sellCurrency,
        uint256 amount,
        uint256 maturesAt,
        uint256 expiresAt
    );
    event ProposalCreated(
        uint256 indexed proposalId,
        uint256 indexed offerId,
        address indexed buyer,
        Currency quoteCurrency,
        uint256 quoteAmount
    );
    event ProposalAccepted(
        uint256 indexed proposalId,
        uint256 indexed offerId,
        address indexed buyer,
        uint256 screenValue,
        uint256 spread,
        uint256 earlyExitPenalty,
        uint256 sellerProceeds
    );
    event OfferCancelled(uint256 indexed offerId);
    event OfferExpiredEvent(uint256 indexed offerId);
    event ProposalCancelled(uint256 indexed proposalId);

    constructor(
        address admin,
        address registry,
        address euroToken,
        address poundToken,
        address dollarToken,
        address initialFeeRecipient,
        uint256 initialSpreadBps,
        uint256 initialEarlyExitPenaltyBps
    ) {
        if (
            admin == address(0) || registry.code.length == 0 || euroToken.code.length == 0
                || poundToken.code.length == 0 || dollarToken.code.length == 0 || euroToken == poundToken
                || euroToken == dollarToken || poundToken == dollarToken || initialFeeRecipient == address(0)
                || initialFeeRecipient == address(this)
        ) revert InvalidAddress();
        _validateFees(initialSpreadBps, initialEarlyExitPenaltyBps);

        identityRegistry = IdentityRegistry(registry);
        feeRecipient = initialFeeRecipient;
        spreadBps = initialSpreadBps;
        earlyExitPenaltyBps = initialEarlyExitPenaltyBps;
        currencyTokens[Currency.EUR] = IERC20(euroToken);
        currencyTokens[Currency.GBP] = IERC20(poundToken);
        currencyTokens[Currency.USD] = IERC20(dollarToken);

        _grantRole(DEFAULT_ADMIN_ROLE, admin);
        _grantRole(MARKET_ADMIN_ROLE, admin);
    }

    /// @notice Sets a demonstration rate as quote-currency units per sell-currency unit, scaled by 1e18.
    function setScreenRate(Currency sellCurrency, Currency quoteCurrency, uint256 rate)
        external
        onlyRole(MARKET_ADMIN_ROLE)
    {
        if (sellCurrency == quoteCurrency) revert InvalidCurrencies();
        if (rate == 0) revert InvalidRate();

        screenRate[sellCurrency][quoteCurrency] = rate;
        emit ScreenRateUpdated(sellCurrency, quoteCurrency, rate);
    }

    /// @notice Updates the structure spread and early-exit fee, both in basis points.
    function setFees(uint256 newSpreadBps, uint256 newEarlyExitPenaltyBps) external onlyRole(MARKET_ADMIN_ROLE) {
        _validateFees(newSpreadBps, newEarlyExitPenaltyBps);
        spreadBps = newSpreadBps;
        earlyExitPenaltyBps = newEarlyExitPenaltyBps;
        emit FeesUpdated(newSpreadBps, newEarlyExitPenaltyBps);
    }

    /// @notice Escrows a seller's currency tokens until the offer settles or closes.
    function createOffer(Currency sellCurrency, uint256 amount, uint256 maturesAt, uint256 expiresAt)
        external
        nonReentrant
        returns (uint256 offerId)
    {
        if (amount == 0) revert InvalidAmount();
        if (expiresAt <= block.timestamp) revert InvalidExpiration();
        _requireApproved(msg.sender);

        IERC20 token = currencyTokens[sellCurrency];
        token.safeTransferFrom(msg.sender, address(this), amount);

        offerId = nextOfferId++;
        offers[offerId] = Offer({
            seller: msg.sender,
            sellCurrency: sellCurrency,
            amount: amount,
            maturesAt: maturesAt,
            expiresAt: expiresAt,
            status: OfferStatus.Active
        });

        emit OfferCreated(offerId, msg.sender, sellCurrency, amount, maturesAt, expiresAt);
    }

    /// @notice Escrows a buyer's price proposal in a different currency token.
    function propose(uint256 offerId, Currency quoteCurrency, uint256 quoteAmount)
        external
        nonReentrant
        returns (uint256 proposalId)
    {
        Offer storage offer = offers[offerId];
        if (offer.status != OfferStatus.Active) revert OfferNotActive();
        if (block.timestamp >= offer.expiresAt) revert OfferExpired();
        if (msg.sender == offer.seller) revert CannotBuyOwnOffer();
        if (quoteAmount == 0) revert InvalidAmount();
        if (quoteCurrency == offer.sellCurrency) revert InvalidCurrencies();
        _requireApproved(msg.sender);

        _quotePrice(offer, quoteCurrency, quoteAmount);
        currencyTokens[quoteCurrency].safeTransferFrom(msg.sender, address(this), quoteAmount);

        proposalId = nextProposalId++;
        proposals[proposalId] = Proposal({
            offerId: offerId,
            buyer: msg.sender,
            quoteCurrency: quoteCurrency,
            quoteAmount: quoteAmount,
            status: ProposalStatus.Pending
        });

        emit ProposalCreated(proposalId, offerId, msg.sender, quoteCurrency, quoteAmount);
    }

    /// @notice Accepts one pending proposal and atomically settles both currencies.
    function acceptProposal(uint256 offerId, uint256 proposalId) external nonReentrant {
        Offer storage offer = offers[offerId];
        Proposal storage proposal = proposals[proposalId];

        if (offer.status != OfferStatus.Active) revert OfferNotActive();
        if (block.timestamp >= offer.expiresAt) revert OfferExpired();
        if (msg.sender != offer.seller) revert NotOfferSeller();
        if (proposal.status != ProposalStatus.Pending) revert ProposalNotPending();
        if (proposal.offerId != offerId) revert ProposalForDifferentOffer();
        _requireApproved(offer.seller);
        _requireApproved(proposal.buyer);

        SettlementQuote memory quote = _quotePrice(offer, proposal.quoteCurrency, proposal.quoteAmount);
        if (quote.spread + quote.earlyExitPenalty > 0) {
            _requireApproved(feeRecipient);
        }

        // Mark both records before token transfers; a failed transfer reverts the full state change.
        offer.status = OfferStatus.Sold;
        proposal.status = ProposalStatus.Accepted;

        currencyTokens[offer.sellCurrency].safeTransfer(proposal.buyer, offer.amount);
        IERC20 quoteToken = currencyTokens[proposal.quoteCurrency];
        quoteToken.safeTransfer(offer.seller, quote.sellerProceeds);
        if (quote.spread > 0) quoteToken.safeTransfer(feeRecipient, quote.spread);
        if (quote.earlyExitPenalty > 0) {
            quoteToken.safeTransfer(feeRecipient, quote.earlyExitPenalty);
        }

        emit ProposalAccepted(
            proposalId,
            offerId,
            proposal.buyer,
            quote.screenValue,
            quote.spread,
            quote.earlyExitPenalty,
            quote.sellerProceeds
        );
    }

    /// @notice Returns the remaining escrow for an offer the seller closes or lets expire.
    function cancelOffer(uint256 offerId) external nonReentrant {
        Offer storage offer = offers[offerId];
        if (offer.status != OfferStatus.Active) revert OfferNotActive();
        if (msg.sender != offer.seller) revert NotOfferSeller();
        _requireApproved(offer.seller);

        offer.status = OfferStatus.Cancelled;
        currencyTokens[offer.sellCurrency].safeTransfer(offer.seller, offer.amount);
        emit OfferCancelled(offerId);
    }

    /// @notice Marks an expired offer and returns its escrow to the seller.
    function expireOffer(uint256 offerId) external nonReentrant {
        Offer storage offer = offers[offerId];
        if (offer.status != OfferStatus.Active) revert OfferNotActive();
        if (block.timestamp < offer.expiresAt) revert OfferNotExpired();
        _requireApproved(offer.seller);

        offer.status = OfferStatus.Expired;
        currencyTokens[offer.sellCurrency].safeTransfer(offer.seller, offer.amount);
        emit OfferExpiredEvent(offerId);
    }

    /// @notice Refunds a proposal when its buyer withdraws or the offer is no longer active.
    function cancelProposal(uint256 proposalId) external nonReentrant {
        Proposal storage proposal = proposals[proposalId];
        if (proposal.status != ProposalStatus.Pending) revert ProposalNotPending();
        if (msg.sender != proposal.buyer) revert NotProposalBuyer();
        _requireApproved(proposal.buyer);

        proposal.status = ProposalStatus.Cancelled;
        currencyTokens[proposal.quoteCurrency].safeTransfer(proposal.buyer, proposal.quoteAmount);
        emit ProposalCancelled(proposalId);
    }

    /// @notice Calculates the screen value, fees, and seller proceeds for a proposal.
    function quoteSettlement(uint256 offerId, uint256 proposalId) external view returns (SettlementQuote memory) {
        Offer storage offer = offers[offerId];
        Proposal storage proposal = proposals[proposalId];
        if (proposal.offerId != offerId) revert ProposalForDifferentOffer();

        return _quotePrice(offer, proposal.quoteCurrency, proposal.quoteAmount);
    }

    /// @notice Previews an offer price before the buyer escrows a proposal.
    function quoteOffer(uint256 offerId, Currency quoteCurrency, uint256 quoteAmount)
        external
        view
        returns (SettlementQuote memory)
    {
        Offer storage offer = offers[offerId];
        if (offer.status != OfferStatus.Active) revert OfferNotActive();
        return _quotePrice(offer, quoteCurrency, quoteAmount);
    }

    function _quotePrice(Offer storage offer, Currency quoteCurrency, uint256 quoteAmount)
        private
        view
        returns (SettlementQuote memory quote)
    {
        uint256 rate = screenRate[offer.sellCurrency][quoteCurrency];
        if (rate == 0) revert RateUnavailable();

        quote.screenValue = Math.mulDiv(offer.amount, rate, RATE_SCALE);
        if (quoteAmount >= quote.screenValue) revert ProposalNotBelowScreenPrice();

        quote.spread = Math.mulDiv(quoteAmount, spreadBps, BPS);
        if (block.timestamp < offer.maturesAt) {
            quote.earlyExitPenalty = Math.mulDiv(quoteAmount, earlyExitPenaltyBps, BPS);
        }

        uint256 totalFees = quote.spread + quote.earlyExitPenalty;
        if (quoteAmount <= totalFees) revert NoSellerProceeds();
        quote.sellerProceeds = quoteAmount - totalFees;
    }

    function _requireApproved(address wallet) private view {
        if (!identityRegistry.isApproved(wallet)) revert WalletNotApproved();
    }

    function _validateFees(uint256 spread, uint256 earlyPenalty) private pure {
        if (spread > MAX_FEE_BPS || earlyPenalty > MAX_FEE_BPS) {
            revert InvalidFee();
        }
    }
}
