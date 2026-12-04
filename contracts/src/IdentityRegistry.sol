
// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";

contract IdentityRegistry is AccessControl {
    bytes32 public constant COMPLIANCE_ROLE =
        keccak256("COMPLIANCE_ROLE");

    struct Identity {
        bool approved;
        bool revoked;
        string jurisdiction;
    }

    mapping(address => Identity) private identities;

    event IdentityApproved(address indexed wallet, string jurisdiction);
    event IdentityRevoked(address indexed wallet);
    event JurisdictionUpdated(address indexed wallet, string jurisdiction);

    error InvalidAddress();
    error InvalidJurisdiction();
    error IdentityAlreadyApproved();
    error IdentityNotApproved();

    constructor(address admin) {
        if (admin == address(0)) revert InvalidAddress();

        _grantRole(DEFAULT_ADMIN_ROLE, admin);
        _grantRole(COMPLIANCE_ROLE, admin);
    }

    function approveIdentity(
        address wallet,
        string calldata jurisdiction
    ) external onlyRole(COMPLIANCE_ROLE) {
        if (wallet == address(0)) revert InvalidAddress();
        if (!_isValidJurisdiction(jurisdiction)) revert InvalidJurisdiction();

        Identity storage identity = identities[wallet];

        if (identity.approved && !identity.revoked) {
            revert IdentityAlreadyApproved();
        }

        identity.approved = true;
        identity.revoked = false;
        identity.jurisdiction = jurisdiction;

        emit IdentityApproved(wallet, jurisdiction);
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

    function updateJurisdiction(
        address wallet,
        string calldata jurisdiction
    ) external onlyRole(COMPLIANCE_ROLE) {
        if (wallet == address(0)) revert InvalidAddress();
        if (!_isValidJurisdiction(jurisdiction)) revert InvalidJurisdiction();

        Identity storage identity = identities[wallet];

        if (!identity.approved || identity.revoked) {
            revert IdentityNotApproved();
        }

        identity.jurisdiction = jurisdiction;

        emit JurisdictionUpdated(wallet, jurisdiction);
    }

    function getIdentity(
        address wallet
    ) external view returns (
        bool approved,
        bool revoked,
        string memory jurisdiction
    ) {
        Identity storage identity = identities[wallet];

        return (
            identity.approved,
            identity.revoked,
            identity.jurisdiction
        );
    }

    function isApproved(address wallet) external view returns (bool) {
        Identity storage identity = identities[wallet];

        return identity.approved && !identity.revoked;
    }

    function _isValidJurisdiction(
        string memory jurisdiction
    ) private pure returns (bool) {
        return
            keccak256(bytes(jurisdiction)) == keccak256(bytes("BR")) ||
            keccak256(bytes(jurisdiction)) == keccak256(bytes("PT")) ||
            keccak256(bytes(jurisdiction)) == keccak256(bytes("ES"));
    }

    function getJurisdiction(
        address wallet
    ) external view returns (string memory) {
        return identities[wallet].jurisdiction;
    }
}