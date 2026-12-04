
// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

import {RegulatedToken} from "./RegulatedToken.sol";

contract SecondaryMarket is AccessControl, ReentrancyGuard {
    uint256 public constant BPS = 10_000;
    uint256 public constant MAX_FEE_BPS = 1_000;

    // Taxa inicial de 2%, paga pelo vendedor.
    uint256 public feeBps = 200;

    RegulatedToken public immutable token;
    address public feeRecipient;

    uint256 public nextOfferId = 1;

    enum OfferStatus {
        Active,
        Sold,
        Cancelled,
        Expired
    }

    struct Offer {
        address seller;
        uint256 amount;
        uint256 price;
        uint256 expiresAt;
        OfferStatus status;
    }

    mapping(uint256 => Offer) public offers;

    // Quantidade reservada em ofertas ativas por vendedor.
    mapping(address => uint256) public activeOfferedAmount;

    // ETH disponível para saque.
    mapping(address => uint256) public pendingWithdrawals;

    error InvalidAddress();
    error InvalidAmount();
    error InvalidPrice();
    error InvalidExpiration();
    error OfferNotActive();
    error OfferExpired();
    error OfferNotExpired();
    error UnauthorizedSeller();
    error CannotBuyOwnOffer();
    error IncorrectPayment();
    error InsufficientAvailableTokens();
    error TokenTransferFailed();
    error InvalidFee();
    error NothingToWithdraw();
    error WithdrawalFailed();

    event OfferCreated(
        uint256 indexed offerId,
        address indexed seller,
        uint256 amount,
        uint256 price,
        uint256 expiresAt
    );

    event OfferAccepted(
        uint256 indexed offerId,
        address indexed buyer,
        uint256 amount,
        uint256 price,
        uint256 fee
    );

    event OfferCancelled(uint256 indexed offerId);
    event OfferExpiredEvent(uint256 indexed offerId);

    event Withdrawal(
        address indexed account,
        uint256 amount
    );

    event FeeUpdated(uint256 newFeeBps);
    event FeeRecipientUpdated(address newRecipient);

    constructor(
            address admin,
            address tokenAddress,
            address initialFeeRecipient
        ) {
            if (
                admin == address(0) ||
                tokenAddress == address(0) ||
                tokenAddress.code.length == 0 ||
                initialFeeRecipient == address(0) ||
                initialFeeRecipient == address(this)
            ) {
                revert InvalidAddress();
            }

            token = RegulatedToken(tokenAddress);
            feeRecipient = initialFeeRecipient;

            _grantRole(DEFAULT_ADMIN_ROLE, admin);
        }

    // ------------------------------------------------
    // CRIAR OFERTA
    // ------------------------------------------------

    function createOffer(
        uint256 amount,
        uint256 price,
        uint256 expiresAt
    ) external returns (uint256 offerId) {
        if (amount == 0) revert InvalidAmount();
        if (price == 0) revert InvalidPrice();

        if (expiresAt <= block.timestamp) {
            revert InvalidExpiration();
        }

        uint256 availableTokens = token.unlockedBalanceOf(msg.sender);

        uint256 alreadyOffered = activeOfferedAmount[msg.sender];

        if (
            alreadyOffered > availableTokens ||
            amount > availableTokens - alreadyOffered
        ) {
            revert InsufficientAvailableTokens();
        }

        offerId = nextOfferId++;

        offers[offerId] = Offer({
            seller: msg.sender,
            amount: amount,
            price: price,
            expiresAt: expiresAt,
            status: OfferStatus.Active
        });

        activeOfferedAmount[msg.sender] += amount;
        token.reserve(msg.sender, amount);

        emit OfferCreated(
            offerId,
            msg.sender,
            amount,
            price,
            expiresAt
        );
    }

    // ------------------------------------------------
    // ACEITAR OFERTA E LIQUIDAR
    // ------------------------------------------------

    function acceptOffer(
        uint256 offerId
    ) external payable nonReentrant {
        Offer storage offer = offers[offerId];

        if (offer.status != OfferStatus.Active) {
            revert OfferNotActive();
        }

        if (block.timestamp >= offer.expiresAt) {
            revert OfferExpired();
        }

        if (msg.sender == offer.seller) {
            revert CannotBuyOwnOffer();
        }

        if (msg.value != offer.price) {
            revert IncorrectPayment();
        }

        // Fecha a oferta antes das chamadas externas.
        // Se alguma operação falhar, toda a transação reverte.
        offer.status = OfferStatus.Sold;

        activeOfferedAmount[offer.seller] -= offer.amount;
        token.releaseReservation(
            offer.seller,
            offer.amount
        );

        // Revalida todas as regras do token na liquidação.
        bool transferred = token.transferFrom(
            offer.seller,
            msg.sender,
            offer.amount
        );

        if (!transferred) {
            revert TokenTransferFailed();
        }

        // O vendedor paga a taxa de negociação.
        uint256 fee = Math.mulDiv(
            offer.price,
            feeBps,
            BPS
        );
        uint256 sellerPayment = offer.price - fee;

        // Pagamentos ficam registrados para saque.
        pendingWithdrawals[offer.seller] += sellerPayment;
        pendingWithdrawals[feeRecipient] += fee;

        emit OfferAccepted(
            offerId,
            msg.sender,
            offer.amount,
            offer.price,
            fee
        );
    }

    // ------------------------------------------------
    // CANCELAR OFERTA
    // ------------------------------------------------

    function cancelOffer(uint256 offerId) external {
        Offer storage offer = offers[offerId];

        if (offer.status != OfferStatus.Active) {
            revert OfferNotActive();
        }

        if (msg.sender != offer.seller) {
            revert UnauthorizedSeller();
        }

        offer.status = OfferStatus.Cancelled;

        activeOfferedAmount[offer.seller] -= offer.amount;
        token.releaseReservation(
            offer.seller,
            offer.amount
        );

        emit OfferCancelled(offerId);
    }

    // ------------------------------------------------
    // EXPIRAR OFERTA
    // ------------------------------------------------

    function expireOffer(uint256 offerId) external {
        Offer storage offer = offers[offerId];

        if (offer.status != OfferStatus.Active) {
            revert OfferNotActive();
        }

        if (block.timestamp < offer.expiresAt) {
            revert OfferNotExpired();
        }

        offer.status = OfferStatus.Expired;

        activeOfferedAmount[offer.seller] -= offer.amount;
        token.releaseReservation(
            offer.seller,
            offer.amount
        );

        emit OfferExpiredEvent(offerId);
    }

    // ------------------------------------------------
    // SACAR ETH
    // ------------------------------------------------

    function withdraw() external nonReentrant {
        uint256 amount = pendingWithdrawals[msg.sender];

        if (amount == 0) {
            revert NothingToWithdraw();
        }

        pendingWithdrawals[msg.sender] = 0;

        (bool success, ) = payable(msg.sender).call{
            value: amount
        }("");

        if (!success) {
            revert WithdrawalFailed();
        }

        emit Withdrawal(msg.sender, amount);
    }

    // ------------------------------------------------
    // ADMINISTRAÇÃO
    // ------------------------------------------------

    function setFeeBps(
        uint256 newFeeBps
    ) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (newFeeBps > MAX_FEE_BPS) {
            revert InvalidFee();
        }

        feeBps = newFeeBps;

        emit FeeUpdated(newFeeBps);
    }

    function setFeeRecipient(
        address newRecipient
    ) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (
            newRecipient == address(0) ||
            newRecipient == address(this)
        ) {
            revert InvalidAddress();
        }

        feeRecipient = newRecipient;

        emit FeeRecipientUpdated(newRecipient);
    }
}