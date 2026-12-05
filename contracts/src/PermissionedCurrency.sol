// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";

import {IdentityRegistry} from "./IdentityRegistry.sol";

/// @title PermissionedCurrency
/// @notice A test currency token that only approved wallets can hold or transfer.
contract PermissionedCurrency is ERC20, AccessControl {
    bytes32 public constant MINTER_ROLE = keccak256("MINTER_ROLE");

    IdentityRegistry public immutable identityRegistry;

    error InvalidAddress();
    error InvalidAmount();
    error SenderNotApproved();
    error RecipientNotApproved();

    event CurrencyMinted(address indexed recipient, uint256 amount);

    constructor(
        string memory tokenName,
        string memory tokenSymbol,
        address admin,
        address registry
    ) ERC20(tokenName, tokenSymbol) {
        if (admin == address(0) || registry == address(0)) {
            revert InvalidAddress();
        }

        identityRegistry = IdentityRegistry(registry);
        _grantRole(DEFAULT_ADMIN_ROLE, admin);
        _grantRole(MINTER_ROLE, admin);
    }

    /// @notice Issues test currency to an approved wallet.
    function mint(address recipient, uint256 amount) external onlyRole(MINTER_ROLE) {
        if (recipient == address(0)) revert InvalidAddress();
        if (amount == 0) revert InvalidAmount();
        if (!identityRegistry.isApproved(recipient)) revert RecipientNotApproved();

        _mint(recipient, amount);
        emit CurrencyMinted(recipient, amount);
    }

    /// @dev Currency tokens use six decimals, matching common fiat minor units.
    function decimals() public pure override returns (uint8) {
        return 6;
    }

    /// @dev Enforces the approved-wallet list on transfers and delegated transfers.
    function _update(address from, address to, uint256 value) internal override {
        if (from != address(0) && !identityRegistry.isApproved(from)) {
            revert SenderNotApproved();
        }
        if (to != address(0) && !identityRegistry.isApproved(to)) {
            revert RecipientNotApproved();
        }

        super._update(from, to, value);
    }
}
