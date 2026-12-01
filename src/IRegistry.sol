// SPDX-License-Identifier: MIT
pragma solidity >=0.8.4;

import {IERC1155, IERC1155MetadataURI} from "./IStandards.sol";
import {IEnhancedAccessControl} from "./IEnhancedAccessControl.sol";

/// @dev All ENSv2 registry profiles in one file.
///      Source: ensdomains/contracts-v2#post-audit-2 `contracts/src/registry/`.
///
///      Hierarchy:
///
///          IRegistry
///          ├── IOwnedRegistry ────┐
///          ├── ITemporalRegistry  │
///          │       │      ITokenizedRegistry (+ IERC1155Singleton, IERC1155MetadataURI)
///          │       └──────┬───────┘
///          │       IStandardRegistry
///          │              │
///          │       IPermissionedRegistry (+ IEnhancedAccessControl, IUnsafeTransferable, IContractNamer)
///          │              │
///          │       IWrapperRegistry

////////////////////////////////////////////////////////////////////////
// Base
////////////////////////////////////////////////////////////////////////

/// @notice Events interface for the registry, following ENSIP-16.
interface IRegistryEvents {
    /// @notice A registry was created/initialized.
    event RegistryCreated();

    /// @notice A label was registered.
    /// @param tokenId The token ID registered.
    /// @param labelHash The label hash registered.
    /// @param label The label registered.
    /// @param owner The owner of the label.
    /// @param expiry The expiry of the label.
    /// @param sender The sender of the call to register.
    event LabelRegistered(
        uint256 indexed tokenId,
        bytes32 indexed labelHash,
        string label,
        address owner,
        uint64 expiry,
        address indexed sender
    );

    /// @notice A label was reserved.
    /// @param tokenId The token ID reserved.
    /// @param labelHash The label hash reserved.
    /// @param label The label reserved.
    /// @param expiry The expiry of the label.
    /// @param sender The sender of the call to reserve.
    event LabelReserved(
        uint256 indexed tokenId, bytes32 indexed labelHash, string label, uint64 expiry, address indexed sender
    );

    /// @notice A label was unregistered.
    /// @param tokenId The token ID unregistered.
    /// @param sender The sender of the call to unregister.
    event LabelUnregistered(uint256 indexed tokenId, address indexed sender);

    /// @notice Expiry of label was changed.
    /// @param tokenId The token ID of the label.
    /// @param newExpiry The new expiry of the label.
    /// @param sender The sender of the call to update the expiry.
    event ExpiryUpdated(uint256 indexed tokenId, uint64 indexed newExpiry, address indexed sender);

    /// @notice Subregistry of label was changed.
    /// @param tokenId The token ID of the label.
    /// @param subregistry The new subregistry.
    /// @param sender The sender of the call to update the subregistry.
    event SubregistryUpdated(uint256 indexed tokenId, IRegistry indexed subregistry, address indexed sender);

    /// @notice Resolver of label was changed.
    /// @param tokenId The token ID of the label.
    /// @param resolver The new resolver.
    /// @param sender The sender of the call to update the resolver.
    event ResolverUpdated(uint256 indexed tokenId, address indexed resolver, address indexed sender);

    /// @notice URI was changed.
    /// @param uri The new URI.
    /// @param renderer The new render address.
    /// @param sender The sender of the call to update the URI.
    event URIUpdated(string uri, address renderer, address indexed sender);

    /// @notice Token was regenerated with a new token ID.
    ///         This occurs when roles are granted or revoked to maintain ERC1155 compliance.
    /// @param oldTokenId The old token ID.
    /// @param newTokenId The new token ID.
    event TokenRegenerated(uint256 indexed oldTokenId, uint256 indexed newTokenId);

    /// @notice Parent was changed.
    /// @param parent The new parent.
    /// @param label The new label.
    /// @param sender The sender of the call to update the parent.
    event ParentUpdated(IRegistry indexed parent, string label, address indexed sender);
}

/// @dev Interface selector: `0x51f67f40`
interface IRegistry is IRegistryEvents {
    /// @notice Fetches the registry for a label.
    /// @param label The label to resolve.
    /// @return The address of the registry for this label, or `address(0)` if none exists.
    function getSubregistry(string calldata label) external view returns (IRegistry);

    /// @notice Fetches the resolver responsible for the specified label.
    /// @param label The label to fetch a resolver for.
    /// @return resolver The address of a resolver responsible for this label, or `address(0)` if none exists.
    function getResolver(string calldata label) external view returns (address);

    /// @notice Get canonical "location" of this registry.
    /// @return parent The canonical parent of this registry.
    /// @return label The canonical subdomain of this registry.
    function getParent() external view returns (IRegistry parent, string memory label);
}

////////////////////////////////////////////////////////////////////////
// Profiles
////////////////////////////////////////////////////////////////////////

/// @notice A registry with owners.
/// @dev Interface selector: `0x63560a8e`
interface IOwnedRegistry is IRegistry {
    /// @notice Fetches the label owner.
    /// @param label The label to query.
    /// @return The owner of the label.
    function findOwner(string calldata label) external view returns (address);
}

/// @notice A registry with expirations.
/// @dev Interface selector: `0x6f537c72`
interface ITemporalRegistry is IRegistry {
    /// @notice Fetches the label expiry.
    /// @param label The label to query.
    /// @return The expiry of the label.
    function findExpiry(string calldata label) external view returns (uint64);
}

/// @notice Extends IERC1155 with an `ownerOf` function that returns the single owner of a token ID
///         (analogous to ERC721's `ownerOf`).
/// @dev Interface selector: `0x6352211e`
interface IERC1155Singleton is IERC1155 {
    /// @notice Returns the owner of a token.
    /// @param id The token ID.
    /// @return owner The owner of the token.
    function ownerOf(uint256 id) external view returns (address owner);
}

/// @notice A tokenized registry.
/// @dev Interface selector: `0x91b3c037`
interface ITokenizedRegistry is IOwnedRegistry, IERC1155Singleton, IERC1155MetadataURI {
    /// @notice Fetches the token ID for a label.
    /// @param label The label to query.
    /// @return The token ID of the label.
    function findTokenId(string calldata label) external view returns (uint256);
}

/// @notice A tokenized registry with registrations that expire.
/// @dev Interface selector: `0xb844ab6c`
interface IStandardRegistry is ITemporalRegistry, ITokenizedRegistry {
    ////////////////////////////////////////////////////////////////////////
    // Errors
    ////////////////////////////////////////////////////////////////////////

    /// @notice Label is already registered.
    /// @dev Error selector: `0xdef545a4`
    error LabelAlreadyRegistered(string label);

    /// @notice Label is expired/unregistered.
    /// @dev Error selector: `0xc44e2374`
    error LabelExpired(uint256 tokenId);

    /// @notice Label expiry cannot be reduced.
    /// @dev Error selector: `0x68c1425a`
    error CannotReduceExpiry(uint64 oldExpiry, uint64 newExpiry);

    /// @notice Label expiry cannot be before now.
    /// @dev Error selector: `0xf1d446c3`
    error CannotSetPastExpiry(uint64 expiry);

    ////////////////////////////////////////////////////////////////////////
    // Functions
    ////////////////////////////////////////////////////////////////////////

    /// @notice Registers a new label.
    /// @param label The label to register.
    /// @param owner The address of the owner of the label.
    /// @param registry The registry to set as the label.
    /// @param resolver The resolver to set for the label.
    /// @param roleBitmap The role bitmap to set for the label.
    /// @param expiry The expiry of the label, in seconds.
    /// @return tokenId The token ID.
    function register(
        string calldata label,
        address owner,
        IRegistry registry,
        address resolver,
        uint256 roleBitmap,
        uint64 expiry
    ) external returns (uint256 tokenId);

    /// @notice Renew a label.
    /// @param anyId The labelhash, token ID, or resource.
    /// @param newExpiry The new expiry, in seconds.
    function renew(uint256 anyId, uint64 newExpiry) external;

    /// @notice Delete a label.
    /// @param anyId The labelhash, token ID, or resource.
    function unregister(uint256 anyId) external;

    /// @notice Change registry of label.
    /// @dev Should emit `SubregistryUpdated`.
    /// @param anyId The labelhash, token ID, or resource.
    /// @param registry The new registry.
    function setSubregistry(uint256 anyId, IRegistry registry) external;

    /// @notice Change resolver of label.
    /// @dev Should emit `ResolverUpdated`.
    /// @param anyId The labelhash, token ID, or resource.
    /// @param resolver The new resolver.
    function setResolver(uint256 anyId, address resolver) external;

    /// @notice Change canonical "location".
    /// @dev Should emit `ParentUpdated`.
    /// @param parent The canonical parent of this registry.
    /// @param label The canonical subdomain of this registry.
    function setParent(IRegistry parent, string calldata label) external;

    /// @notice Get expiry of label.
    /// @param anyId The labelhash, token ID, or resource.
    /// @return expiry The expiry of the label, in seconds.
    function getExpiry(uint256 anyId) external view returns (uint64 expiry);
}

////////////////////////////////////////////////////////////////////////
// Permissioned Registry
////////////////////////////////////////////////////////////////////////

/// @notice Interface for `ERC721` or `ERC1155Singleton` for an additional transfer method.
/// @dev Interface selector: `0x35aee916`
interface IUnsafeTransferable {
    /// @notice Transfer a token without safety checks.
    /// @param to Address to transfer to.
    /// @param tokenId The token ID.
    /// @param data Additional calldata passed to receiver hooks.
    function unsafeTransfer(address to, uint256 tokenId, bytes calldata data) external;

    /// @notice Batch transfer multiple tokens without safety checks.
    /// @param to Address to transfer to.
    /// @param tokenIds Array of token IDs.
    /// @param data Additional calldata passed to receiver hooks.
    function unsafeBatchTransfer(address to, uint256[] calldata tokenIds, bytes calldata data) external;
}

/// @dev Interface selector: `0x6f3ff726`
interface IContractNamer {
    /// @notice Determine if an account is authorized to name this contract.
    ///         Called by reverse registrars.
    /// @param namer The address to check.
    /// @return `true` if authorized.
    function isContractNamer(address namer) external view returns (bool);
}

/// @dev Interface selector: `0x6c55e19b`
interface IRegistryURIRenderer {
    /// @notice Generate URI for `tokenId` from `registry`.
    /// @param registry The registry.
    /// @param tokenId The token ID in the registry.
    /// @return The generated URI.
    function renderURI(IRegistry registry, uint256 tokenId) external view returns (string memory);
}

/// @dev Interface selector: `0xc18bd555`
interface IPermissionedRegistry is IStandardRegistry, IEnhancedAccessControl, IUnsafeTransferable, IContractNamer {
    ////////////////////////////////////////////////////////////////////////
    // Types
    ////////////////////////////////////////////////////////////////////////

    /// @notice The registration status of a label.
    enum Status {
        AVAILABLE,
        RESERVED,
        REGISTERED
    }

    /// @notice The registration state of a label.
    struct State {
        Status status; // getStatus()
        uint64 expiry; // getExpiry()
        address latestOwner; // latestOwnerOf()
        uint256 tokenId; // getTokenId()
        uint256 resource; // getResource()
    }

    ////////////////////////////////////////////////////////////////////////
    // Events
    ////////////////////////////////////////////////////////////////////////

    /// @notice Associate a token with an EAC resource.
    /// @param tokenId The token ID.
    /// @param resource The EAC resource.
    event TokenResource(uint256 indexed tokenId, uint256 indexed resource);

    ////////////////////////////////////////////////////////////////////////
    // Errors
    ////////////////////////////////////////////////////////////////////////

    /// @notice Label cannot be reserved again.
    /// @dev Error selector: `0xf60759e0`
    error LabelAlreadyReserved(string label);

    /// @notice Transfer is not allowed due to missing `CAN_TRANSFER_ADMIN` role.
    /// @dev Error selector: `0xe58f6d5a`
    error TransferDisallowed(uint256 tokenId, address from);

    /// @notice Safe transfer is not allowed because the registry is not emancipated.
    /// @dev Error selector: `0x54838f98`
    error TransferUnsafeUntilRegistryIsEmancipated();

    /// @notice Safe transfer is not allowed because the token has non-owner roles.
    /// @dev Error selector: `0x677f1c18`
    error TransferUnsafeWithMultipleAssignees(uint256 tokenId, address from);

    ////////////////////////////////////////////////////////////////////////
    // Functions
    ////////////////////////////////////////////////////////////////////////

    /// @notice Change metadata parameters.
    /// @dev Should emit `URIUpdated`.
    /// @param uri The new URI.
    /// @param renderer The new renderer address.
    function setURI(string calldata uri, IRegistryURIRenderer renderer) external;

    /// @notice Get metadata parameters.
    /// @return uri The metadata URI.
    /// @return renderer The metadata renderer address.
    function getURI() external view returns (string memory uri, IRegistryURIRenderer renderer);

    /// @notice Get the latest owner of a token.
    ///         If the token was burned, returns null.
    /// @param tokenId The token ID to query.
    /// @return owner The latest owner address.
    function latestOwnerOf(uint256 tokenId) external view returns (address owner);

    /// @notice Get the state of a label.
    /// @param anyId The labelhash, token ID, or resource.
    /// @return state The state of the label.
    function getState(uint256 anyId) external view returns (State memory state);

    /// @notice Get `Status` from `anyId`.
    /// @param anyId The labelhash, token ID, or resource.
    /// @return status The status of the label.
    function getStatus(uint256 anyId) external view returns (Status status);

    /// @notice Get `resource` from `anyId`.
    /// @param anyId The labelhash, token ID, or resource.
    /// @return resource The resource.
    function getResource(uint256 anyId) external view returns (uint256 resource);

    /// @notice Get `tokenId` from `anyId`.
    /// @param anyId The labelhash, token ID, or resource.
    /// @return tokenId The token ID.
    function getTokenId(uint256 anyId) external view returns (uint256 tokenId);

    /// @notice Get token owner from `anyId`.
    /// @param anyId The labelhash, token ID, or resource.
    /// @return owner The token owner.
    function getOwner(uint256 anyId) external view returns (address owner);

    /// @notice Return `true` if the tokens cannot be controlled by root.
    function isEmancipated() external view returns (bool);
}

/// @notice Interface for a registry that manages a locked NameWrapper name.
/// @dev Interface selector: `0xf5586a0b`
interface IWrapperRegistry is IPermissionedRegistry {
    /// @notice Name cannot be registered because unmigrated NameWrapper token exists.
    /// @dev Error selector: `0x408fa1b8`
    error NameRequiresMigration();

    /// @notice Returns the DNS-encoded name for this registry.
    function getWrappedName() external view returns (bytes memory);

    /// @notice Returns the NameWrapper node (namehash).
    function getWrappedNode() external view returns (bytes32);
}

/// @notice Interface for initializing a `WrapperRegistry`.
/// @dev Interface selector: `0x6910e334`
interface IWrapperRegistryInitializable {
    /// @notice Initialize the contract.
    /// @param node Namehash of this registry.
    /// @param parentRegistry The parent of this registry.
    function initialize(bytes32 node, IRegistry parentRegistry) external;
}

////////////////////////////////////////////////////////////////////////
// Roles
////////////////////////////////////////////////////////////////////////

/// @dev Defines the registry-specific roles used by `PermissionedRegistry` within the
///      `EnhancedAccessControl` nybble-packed bitmap system. Each role occupies one nybble (4 bits)
///      at a specific index, with its admin counterpart shifted 128 bits higher.
library RegistryRolesLib {
    /// @dev Nybble 0: authorizes registering and reserving new names. Root only.
    uint256 internal constant ROLE_REGISTRAR = 1 << 0;
    /// @dev Nybble 32: authorizes setting `ROLE_REGISTRAR`.
    uint256 internal constant ROLE_REGISTRAR_ADMIN = ROLE_REGISTRAR << 128;

    /// @dev Nybble 1: authorizes registering a reserved name (promoting it from RESERVED to REGISTERED). Root-only.
    uint256 internal constant ROLE_REGISTER_RESERVED = 1 << 4;
    /// @dev Nybble 33: authorizes setting `ROLE_REGISTER_RESERVED`.
    uint256 internal constant ROLE_REGISTER_RESERVED_ADMIN = ROLE_REGISTER_RESERVED << 128;

    /// @dev Nybble 2: authorizes setting the parent registry. Root-only.
    uint256 internal constant ROLE_SET_PARENT = 1 << 8;
    /// @dev Nybble 34: authorizes setting `ROLE_SET_PARENT`.
    uint256 internal constant ROLE_SET_PARENT_ADMIN = ROLE_SET_PARENT << 128;

    /// @dev Nybble 3: authorizes unregistering names. Root or token.
    uint256 internal constant ROLE_UNREGISTER = 1 << 12;
    /// @dev Nybble 35: authorizes setting `ROLE_UNREGISTER`.
    uint256 internal constant ROLE_UNREGISTER_ADMIN = ROLE_UNREGISTER << 128;

    /// @dev Nybble 4: authorizes extending name expiry. Root-only.
    uint256 internal constant ROLE_RENEW = 1 << 16;
    /// @dev Nybble 36: authorizes setting `ROLE_RENEW`.
    uint256 internal constant ROLE_RENEW_ADMIN = ROLE_RENEW << 128;

    /// @dev Nybble 5: authorizes changing a name's child registry. Root or token.
    uint256 internal constant ROLE_SET_SUBREGISTRY = 1 << 20;
    /// @dev Nybble 37: authorizes setting `ROLE_SET_SUBREGISTRY`.
    uint256 internal constant ROLE_SET_SUBREGISTRY_ADMIN = ROLE_SET_SUBREGISTRY << 128;

    /// @dev Nybble 6: authorizes changing a name's resolver. Root or token.
    uint256 internal constant ROLE_SET_RESOLVER = 1 << 24;
    /// @dev Nybble 38: authorizes setting `ROLE_SET_RESOLVER`.
    uint256 internal constant ROLE_SET_RESOLVER_ADMIN = ROLE_SET_RESOLVER << 128;

    /// @dev Nybble 7: marks a registry for transfer.
    ///      This role is only checked on the child registry.
    uint256 internal constant ROLE_CAN_TRANSFER = 1 << 28;
    /// @dev Nybble 39: authorizes ERC1155 token transfers.
    ///      This role is only checked on the token owner, not the operator.
    uint256 internal constant ROLE_CAN_TRANSFER_ADMIN = ROLE_CAN_TRANSFER << 128;

    /// @dev Nybble 8: tags a name that was registered via `ROLE_REGISTER_RESERVED`. Token only. Not revokable.
    uint256 internal constant ROLE_WAS_RESERVED = (1 << 32);

    /// @dev Nybble 9: authorizes setting the URI. Root-only.
    uint256 internal constant ROLE_SET_URI = 1 << 36;
    /// @dev Nybble 41: authorizes setting `ROLE_SET_URI`.
    uint256 internal constant ROLE_SET_URI_ADMIN = ROLE_SET_URI << 128;

    /// @dev Nybble 30: authorizes contract naming. Root-only.
    uint256 internal constant ROLE_CAN_NAME = 1 << 120;
    /// @dev Nybble 62: authorizes setting ROLE_CAN_NAME.
    uint256 internal constant ROLE_CAN_NAME_ADMIN = ROLE_CAN_NAME << 128;

    /// @dev Nybble 31: authorizes UUPS proxy upgrades. Root-only.
    uint256 internal constant ROLE_UPGRADE = 1 << 124;
    /// @dev Nybble 63: authorizes setting `ROLE_UPGRADE`.
    uint256 internal constant ROLE_UPGRADE_ADMIN = ROLE_UPGRADE << 128;

    /// @dev Roles that violate emancipation.
    ///      Does not include `ROLE_RENEW` and `ROLE_RENEW_ADMIN` (can only `renew()`).
    ///      Does not include `ROLE_UPGRADE` and `ROLE_UPGRADE_ADMIN` (see: `UserRegistry`).
    uint256 internal constant UNEMANCIPATED_ROLE_BITMAP = ROLE_CAN_TRANSFER_ADMIN | ROLE_SET_SUBREGISTRY
        | ROLE_SET_SUBREGISTRY_ADMIN | ROLE_SET_RESOLVER | ROLE_SET_RESOLVER_ADMIN | ROLE_UNREGISTER
        | ROLE_UNREGISTER_ADMIN;

    /// @dev Roles that should cause token regeneration.
    uint256 internal constant REGENERATION_ROLE_BITMAP = UNEMANCIPATED_ROLE_BITMAP | ROLE_CAN_TRANSFER;
}
