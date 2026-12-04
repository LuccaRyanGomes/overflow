
// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {IdentityRegistry} from "./IdentityRegistry.sol";
import {BackingRegistry} from "./BackingRegistry.sol";

contract ComplianceManager is AccessControl {
    bytes32 public constant POLICY_ADMIN_ROLE =
        keccak256("POLICY_ADMIN_ROLE");

    uint256 public constant MAX_SUPPLY = 1000;

    IdentityRegistry public immutable identityRegistry;
    BackingRegistry public immutable backingRegistry;

    uint256 public maxConcentration;
    uint256 public holdingPeriod;

    mapping(bytes32 => bool) public allowedJurisdictions;

    error InvalidAddress();
    error InvalidPolicy();
    error InvalidAmount();
    error UnsupportedJurisdiction();

    error AssetNotBacked();
    error SenderNotApproved();
    error RecipientNotApproved();
    error SenderJurisdictionNotAllowed();
    error RecipientJurisdictionNotAllowed();
    error InsufficientUnlockedBalance();
    error ConcentrationLimitExceeded();
    error SelfTransferNotAllowed();

    event ConcentrationLimitUpdated(uint256 newLimit);
    event HoldingPeriodUpdated(uint256 newPeriod);
    event JurisdictionUpdated(string jurisdiction, bool allowed);

    constructor(
        address admin,
        address identityRegistryAddress,
        address backingRegistryAddress,
        uint256 initialConcentration,
        uint256 initialHoldingPeriod
    ) {
        if (
            admin == address(0) ||
            identityRegistryAddress == address(0) ||
            backingRegistryAddress == address(0)
        ) revert InvalidAddress();

        if (
            initialConcentration == 0 ||
            initialConcentration > MAX_SUPPLY
        ) revert InvalidPolicy();

        identityRegistry = IdentityRegistry(identityRegistryAddress);
        backingRegistry = BackingRegistry(backingRegistryAddress);

        maxConcentration = initialConcentration;
        holdingPeriod = initialHoldingPeriod;

        _grantRole(DEFAULT_ADMIN_ROLE, admin);
        _grantRole(POLICY_ADMIN_ROLE, admin);

        allowedJurisdictions[keccak256(bytes("BR"))] = true;
        allowedJurisdictions[keccak256(bytes("PT"))] = true;
        allowedJurisdictions[keccak256(bytes("ES"))] = true;
    }

    function validateTransfer(
        address from,
        address to,
        uint256 amount,
        uint256 senderUnlockedBalance,
        uint256 recipientBalance
    ) external view returns (bool) {
        // 1. Autotransferência
        if (from == to) revert SelfTransferNotAllowed();

        if (amount == 0) revert InvalidAmount();

        // 2. Elegibilidade
        if (!identityRegistry.isApproved(from)) {
            revert SenderNotApproved();
        }

        if (!identityRegistry.isApproved(to)) {
            revert RecipientNotApproved();
        }

        // 3. Jurisdição
        string memory senderJurisdiction =
            identityRegistry.getJurisdiction(from);

        string memory recipientJurisdiction =
            identityRegistry.getJurisdiction(to);

        if (!_isAllowedJurisdiction(senderJurisdiction)) {
            revert SenderJurisdictionNotAllowed();
        }

        if (!_isAllowedJurisdiction(recipientJurisdiction)) {
            revert RecipientJurisdictionNotAllowed();
        }

        // 4. Validade do lastro
        if (!backingRegistry.isAttestationValid()) {
            revert AssetNotBacked();
        }

        // 5. Carência
        if (senderUnlockedBalance < amount) {
            revert InsufficientUnlockedBalance();
        }

        // 6. Concentração
        if (
            amount > maxConcentration ||
            recipientBalance > maxConcentration - amount
        ) {
            revert ConcentrationLimitExceeded();
        }

        return true;
    }

    function setMaxConcentration(
        uint256 newLimit
    ) external onlyRole(POLICY_ADMIN_ROLE) {
        if (newLimit == 0 || newLimit > MAX_SUPPLY) {
            revert InvalidPolicy();
        }

        maxConcentration = newLimit;

        emit ConcentrationLimitUpdated(newLimit);
    }

    function setHoldingPeriod(
        uint256 newPeriod
    ) external onlyRole(POLICY_ADMIN_ROLE) {
        if (newPeriod == 0) revert InvalidPolicy();

        holdingPeriod = newPeriod;

        emit HoldingPeriodUpdated(newPeriod);
    }

    function setJurisdiction(
        string calldata jurisdiction,
        bool allowed
    ) external onlyRole(POLICY_ADMIN_ROLE) {
        bytes32 jurisdictionHash = keccak256(bytes(jurisdiction));

        if (
            jurisdictionHash != keccak256(bytes("BR")) &&
            jurisdictionHash != keccak256(bytes("PT")) &&
            jurisdictionHash != keccak256(bytes("ES"))
        ) {
            revert UnsupportedJurisdiction();
        }

        allowedJurisdictions[jurisdictionHash] = allowed;

        emit JurisdictionUpdated(jurisdiction, allowed);
    }

    function _isAllowedJurisdiction(
        string memory jurisdiction
    ) private view returns (bool) {
        return allowedJurisdictions[keccak256(bytes(jurisdiction))];
    }
}