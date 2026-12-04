
// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";

import {ComplianceManager} from "./ComplianceManager.sol";
import {IdentityRegistry} from "./IdentityRegistry.sol";
import {BackingRegistry} from "./BackingRegistry.sol";

contract RegulatedToken is ERC20, AccessControl {
    bytes32 public constant MINTER_ROLE = keccak256("MINTER_ROLE");
    bytes32 public constant MARKET_ROLE = keccak256("MARKET_ROLE");

    uint256 public constant MAX_SUPPLY = 1000;

    ComplianceManager public immutable complianceManager;
    IdentityRegistry public immutable identityRegistry;
    BackingRegistry public immutable backingRegistry;

    struct Lot {
        uint256 amount;
        uint256 unlockAt;
    }

    mapping(address => Lot[]) private lots;
    mapping(address => uint256) public reservedBalance;

    error InvalidAddress();
    error InvalidAmount();
    error MaximumSupplyExceeded();
    error RecipientNotApproved();
    error RecipientJurisdictionNotAllowed();
    error ConcentrationLimitExceeded();
    error AssetNotBacked();
    error InsufficientUnlockedBalance();
    error BurnNotSupported();
    error TransferNotCompliant();
    error InsufficientAvailableBalance();
    error InvalidReservation();

    event TokensMinted(address indexed recipient, uint256 amount);
    event LotCreated(
        address indexed wallet,
        uint256 amount,
        uint256 unlockAt
    );

    constructor(
        address admin,
        string memory tokenName,
        string memory tokenSymbol,
        address complianceManagerAddress
    ) ERC20(tokenName, tokenSymbol) {
        if (
            admin == address(0) ||
            complianceManagerAddress == address(0)
        ) {
            revert InvalidAddress();
        }

        complianceManager = ComplianceManager(complianceManagerAddress);

        identityRegistry = IdentityRegistry(
            address(complianceManager.identityRegistry())
        );

        backingRegistry = BackingRegistry(
            address(complianceManager.backingRegistry())
        );

        _grantRole(DEFAULT_ADMIN_ROLE, admin);
        _grantRole(MINTER_ROLE, admin);
    }

    // ------------------------------------------------
    // MINT
    // ------------------------------------------------

    function mint(
        address recipient,
        uint256 amount
    ) external onlyRole(MINTER_ROLE) {
        if (recipient == address(0)) revert InvalidAddress();
        if (amount == 0) revert InvalidAmount();

        _mint(recipient, amount);

        emit TokensMinted(recipient, amount);
    }

    // ------------------------------------------------
    // CARÊNCIA
    // ------------------------------------------------

    function unlockedBalanceOf(
        address wallet
    ) public view returns (uint256 unlocked) {
        Lot[] storage walletLots = lots[wallet];

        for (uint256 i = 0; i < walletLots.length; i++) {
            if (block.timestamp >= walletLots[i].unlockAt) {
                unlocked += walletLots[i].amount;
            }
        }
    }

    function getLotCount(
        address wallet
    ) external view returns (uint256) {
        return lots[wallet].length;
    }

    function getLot(
        address wallet,
        uint256 index
    ) external view returns (uint256 amount, uint256 unlockAt) {
        Lot storage lot = lots[wallet][index];

        return (lot.amount, lot.unlockAt);
    }

    // ------------------------------------------------
    // RESERVAS DO MERCADO
    // ------------------------------------------------

    function reserve(
        address wallet,
        uint256 amount
    ) external onlyRole(MARKET_ROLE) {
        if (wallet == address(0)) revert InvalidAddress();
        if (amount == 0) revert InvalidAmount();

        uint256 unlocked = unlockedBalanceOf(wallet);
        uint256 reserved = reservedBalance[wallet];

        if (reserved > unlocked || amount > unlocked - reserved) {
            revert InsufficientAvailableBalance();
        }

        reservedBalance[wallet] += amount;
    }

    function releaseReservation(
        address wallet,
        uint256 amount
    ) external onlyRole(MARKET_ROLE) {
        if (amount == 0 || amount > reservedBalance[wallet]) {
            revert InvalidReservation();
        }

        reservedBalance[wallet] -= amount;
    }

    // ------------------------------------------------
    // ERC20 VALIDATION
    // ------------------------------------------------

    function _update(
        address from,
        address to,
        uint256 value
    ) internal override {
        // MINT
        if (from == address(0)) {
            _validateMint(to, value);

            super._update(from, to, value);

            _createLot(to, value);

            return;
        }

        // BURN
        if (to == address(0)) {
            revert BurnNotSupported();
        }

        // TRANSFER / TRANSFERFROM
        if (!backingRegistry.hasSufficientBacking(totalSupply())) {
            revert AssetNotBacked();
        }

        uint256 unlocked = unlockedBalanceOf(from);
        uint256 reserved = reservedBalance[from];

        if (reserved > unlocked) {
            revert InsufficientAvailableBalance();
        }

        uint256 availableUnlocked = unlocked - reserved;

        bool isValid = complianceManager.validateTransfer(
            from,
            to,
            value,
            availableUnlocked,
            balanceOf(to)
        );

        if (!isValid) revert TransferNotCompliant();

        _consumeUnlockedLots(from, value);

        super._update(from, to, value);

        // Todo recebimento cria um novo lote.
        _createLot(to, value);
    }

    // ------------------------------------------------
    // MINT VALIDATION
    // ------------------------------------------------

    function _validateMint(
        address recipient,
        uint256 amount
    ) private view {
        if (recipient == address(0)) revert InvalidAddress();
        if (amount == 0) revert InvalidAmount();

        if (amount > MAX_SUPPLY - totalSupply()) {
            revert MaximumSupplyExceeded();
        }

        if (!identityRegistry.isApproved(recipient)) {
            revert RecipientNotApproved();
        }

        string memory jurisdiction =
            identityRegistry.getJurisdiction(recipient);

        if (
            !complianceManager.allowedJurisdictions(
                keccak256(bytes(jurisdiction))
            )
        ) {
            revert RecipientJurisdictionNotAllowed();
        }

        uint256 concentrationLimit =
            complianceManager.maxConcentration();

        if (
            amount > concentrationLimit ||
            balanceOf(recipient) > concentrationLimit - amount
        ) {
            revert ConcentrationLimitExceeded();
        }

        if (
            !backingRegistry.hasSufficientBacking(
                totalSupply() + amount
            )
        ) {
            revert AssetNotBacked();
        }
    }

    // ------------------------------------------------
    // LOT MANAGEMENT
    // ------------------------------------------------

    function _createLot(
        address wallet,
        uint256 amount
    ) private {
        if (amount == 0) return;

        uint256 unlockAt =
            block.timestamp + complianceManager.holdingPeriod();

        lots[wallet].push(
            Lot({
                amount: amount,
                unlockAt: unlockAt
            })
        );

        emit LotCreated(wallet, amount, unlockAt);
    }

    function _consumeUnlockedLots(
        address wallet,
        uint256 amount
    ) private {
        Lot[] storage walletLots = lots[wallet];

        uint256 remaining = amount;
        uint256 i = 0;

        while (i < walletLots.length && remaining > 0) {
            Lot storage lot = walletLots[i];

            if (
                block.timestamp >= lot.unlockAt &&
                lot.amount > 0
            ) {
                uint256 consumed =
                    lot.amount < remaining ? lot.amount : remaining;

                lot.amount -= consumed;
                remaining -= consumed;
            }

            if (lot.amount == 0) {
                walletLots[i] = walletLots[walletLots.length - 1];
                walletLots.pop();
            } else {
                i++;
            }
        }

        if (remaining > 0) {
            revert InsufficientUnlockedBalance();
        }
    }
    function decimals() public pure override returns (uint8) {
        return 0;
    }
}