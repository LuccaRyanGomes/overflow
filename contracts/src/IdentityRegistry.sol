
// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";

/// @notice Stores wallet approval and compliance outcomes without participant details.
contract IdentityRegistry is AccessControl {
    bytes32 public constant COMPLIANCE_ROLE =
        keccak256("COMPLIANCE_ROLE");

    struct Identity {
        bool approved;
        bool revoked;
        bool jurisdictionAllowed;
    }

    mapping(address => Identity) private identities;

    event IdentityApproved(address indexed wallet, bool jurisdictionAllowed);
    event IdentityRevoked(address indexed wallet);
    event JurisdictionEligibilityUpdated(address indexed wallet, bool allowed);

    error InvalidAddress();
    error IdentityAlreadyApproved();
    error IdentityNotApproved();

    constructor(address admin) {
        if (admin == address(0)) revert InvalidAddress();

        _grantRole(DEFAULT_ADMIN_ROLE, admin);
        _grantRole(COMPLIANCE_ROLE, admin);
    }

    /// @notice Records a compliance decision; the jurisdiction itself stays off-chain.
    function approveIdentity(
        address wallet,
        bool jurisdictionAllowed
    ) external onlyRole(COMPLIANCE_ROLE) {
        if (wallet == address(0)) revert InvalidAddress();

        Identity storage identity = identities[wallet];

        if (identity.approved && !identity.revoked) {
            revert IdentityAlreadyApproved();
        }

        identity.approved = true;
        identity.revoked = false;
        identity.jurisdictionAllowed = jurisdictionAllowed;

        emit IdentityApproved(wallet, jurisdictionAllowed);
    }

    function revokeIdentity(
        address wallet
    ) external onlyRole(COMPLIANCE_ROLE) {
        if (wallet == address(0)) revert InvalidAddress();

        Identity storage identity = identities[wallet];

        if (!identity.approved || identity.revoked) {
            revert IdentityNotApproved();
        }

        identity.revoked = true;

        emit IdentityRevoked(wallet);
    }

    /// @notice Stores only the compliance result, keeping the wallet's country off-chain.
    function setJurisdictionEligibility(
        address wallet,
        bool allowed
    ) external onlyRole(COMPLIANCE_ROLE) {
        if (wallet == address(0)) revert InvalidAddress();

        Identity storage identity = identities[wallet];

        if (!identity.approved || identity.revoked) {
            revert IdentityNotApproved();
        }

        identity.jurisdictionAllowed = allowed;

        emit JurisdictionEligibilityUpdated(wallet, allowed);
    }

    function getIdentity(
        address wallet
    ) external view returns (
        bool approved,
        bool revoked,
        bool jurisdictionAllowed
    ) {
        Identity storage identity = identities[wallet];

        return (
            identity.approved,
            identity.revoked,
            identity.jurisdictionAllowed
        );
    }

    function isApproved(address wallet) external view returns (bool) {
        Identity storage identity = identities[wallet];

        return identity.approved && !identity.revoked;
    }

    /// @notice Returns only whether the off-chain jurisdiction review passed.
    function isJurisdictionAllowed(address wallet) external view returns (bool) {
        return identities[wallet].jurisdictionAllowed;
    }
}
