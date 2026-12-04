
// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";

contract BackingRegistry is AccessControl {
    bytes32 public constant ISSUER_ROLE = keccak256("ISSUER_ROLE");

    struct Attestation {
        address issuer;
        uint256 issuedAt;
        uint256 expiresAt;
        uint256 quantity;
        bool revoked;
    }

    Attestation private currentAttestation;

    event AttestationRegistered(
        address indexed issuer,
        uint256 quantity,
        uint256 issuedAt,
        uint256 expiresAt
    );

    event AttestationRevoked(address indexed issuer);

    error InvalidAddress();
    error InvalidQuantity();
    error InvalidExpiration();
    error NoValidAttestation();
    error InsufficientBacking();
    error AttestationAlreadyRevoked();

    constructor(address admin) {
        if (admin == address(0)) revert InvalidAddress();

        _grantRole(DEFAULT_ADMIN_ROLE, admin);
        _grantRole(ISSUER_ROLE, admin);
    }

    function registerAttestation(
        uint256 quantity,
        uint256 validityPeriod
    ) external onlyRole(ISSUER_ROLE) {
        if (quantity == 0) revert InvalidQuantity();
        if (validityPeriod == 0) revert InvalidExpiration();

        uint256 issuedAt = block.timestamp;
        uint256 expiresAt = issuedAt + validityPeriod;

        currentAttestation = Attestation({
            issuer: msg.sender,
            issuedAt: issuedAt,
            expiresAt: expiresAt,
            quantity: quantity,
            revoked: false
        });

        emit AttestationRegistered(
            msg.sender,
            quantity,
            issuedAt,
            expiresAt
        );
    }

    function revokeAttestation() external onlyRole(ISSUER_ROLE) {
        if (currentAttestation.issuer == address(0)) {
            revert NoValidAttestation();
        }

        if (currentAttestation.revoked) {
            revert AttestationAlreadyRevoked();
        }

        currentAttestation.revoked = true;

        emit AttestationRevoked(msg.sender);
    }

    function isAttestationValid() public view returns (bool) {
        return
            currentAttestation.issuer != address(0) &&
            !currentAttestation.revoked &&
            block.timestamp <= currentAttestation.expiresAt;
    }

    function hasSufficientBacking(
        uint256 requiredQuantity
    ) external view returns (bool) {
        if (!isAttestationValid()) return false;

        return currentAttestation.quantity >= requiredQuantity;
    }

    function getAttestation()
        external
        view
        returns (
            address issuer,
            uint256 issuedAt,
            uint256 expiresAt,
            uint256 quantity,
            bool revoked
        )
    {
        Attestation storage attestation = currentAttestation;

        return (
            attestation.issuer,
            attestation.issuedAt,
            attestation.expiresAt,
            attestation.quantity,
            attestation.revoked
        );
    }
}