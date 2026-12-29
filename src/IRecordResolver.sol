// SPDX-License-Identifier: MIT
pragma solidity >=0.8.4;

import {
    IExtendedResolver,
    IMulticallable,
    IABISetter,
    IAddressSetter,
    IContenthashSetter,
    IDataSetter,
    IInterfaceSetter,
    INameSetter,
    ITextSetter
} from "./IResolverProfiles.sol";
import {IEnhancedAccessControl, Grant} from "./IEnhancedAccessControl.sol";

/// @dev All ENSv2 record resolver interfaces in one file.
///
///      Source: ensdomains/contracts-v2#post-audit-2 `contracts/src/resolver/`.
///      `ISharedResolver`: ensdomains/contracts-v2#feat/shared-resolver (PR 421, not merged yet).
///
///      Hierarchy:
///
///          IRecordResolver (+ IExtendedResolver, IMulticallable, all setter profiles)
///          ├── IPermissionedResolver (+ IEnhancedAccessControl)
///          └── ISharedResolver

////////////////////////////////////////////////////////////////////////
// Base
////////////////////////////////////////////////////////////////////////

/// @dev Interface selector: `0x00000000` (no functions of its own)
interface IRecordResolver is
    IExtendedResolver,
    IMulticallable,
    IABISetter,
    IAddressSetter,
    IContenthashSetter,
    IDataSetter,
    IInterfaceSetter,
    INameSetter,
    ITextSetter
{
    ////////////////////////////////////////////////////////////////////////
    // Events
    ////////////////////////////////////////////////////////////////////////

    /// @notice A record resolver was created/initialized.
    event ResolverCreated();

    /// @notice `name` was associated with a record.
    ///         If `recordId = 0`, the `name` was unassociated.
    /// @param recordId The record ID.
    /// @param node The namehash of name.
    /// @param name The DNS-encoded name.
    event Linked(uint256 indexed recordId, bytes32 indexed node, bytes name);

    /// @notice All values assocated with `recordId` were cleared.
    /// @param recordId The record ID.
    event Cleared(uint256 indexed recordId);

    ////////////////////////////////////////////////////////////////////////
    // Errors
    ////////////////////////////////////////////////////////////////////////

    /// @notice Record does not exist.
    /// @dev Error selector: `0xf2a3e8db`
    error InvalidRecord();

    /// @notice The resolver profile cannot be answered.
    /// @dev Error selector: `0x7b1c461b`
    error UnsupportedResolverProfile(bytes4 selector);
}

////////////////////////////////////////////////////////////////////////
// Shared Resolver
////////////////////////////////////////////////////////////////////////

/// @notice Interface for a public resolver that respects the ENSv2 registry and uses name-based setters.
///         DRAFT: from an open contracts-v2 pull request, so it may change before release.
/// @dev Interface selector: `0xfa89c1e0`
interface ISharedResolver is IRecordResolver {
    ////////////////////////////////////////////////////////////////////////
    // Events
    ////////////////////////////////////////////////////////////////////////

    /// @notice Authorization for `name` has changed.
    /// @param recordId The record ID.
    /// @param owner The owner account.
    /// @param operator The authorized account.
    /// @param approved The authorization state.
    event ApprovalUpdated(uint256 indexed recordId, address indexed owner, address indexed operator, bool approved);

    ////////////////////////////////////////////////////////////////////////
    // Errors
    ////////////////////////////////////////////////////////////////////////

    /// @notice Caller cannot modify name.
    /// @dev Error selector: `0x76652b32`
    error CannotModifyName(bytes name);

    ////////////////////////////////////////////////////////////////////////
    // Functions
    ////////////////////////////////////////////////////////////////////////

    /// @notice Clear all records for `name`.
    /// @param name The DNS-encoded name.
    function clear(bytes calldata name) external;

    /// @notice Authorize `operator` for `name`.
    ///         Use root name to authorize all names.
    /// @param name The DNS-encoded name.
    /// @param operator The account to authorize.
    /// @param approved The authorization state.
    function approve(bytes calldata name, address operator, bool approved) external;

    /// @notice Check if `operator` is approved by `owner` for `name`.
    /// @param name The DNS-encoded name.
    /// @param owner The owner account.
    /// @param operator The authorized account.
    /// @return `true` if `operator` is approved.
    function isApproved(bytes calldata name, address owner, address operator) external view returns (bool);

    /// @notice Determine if `operator` is authorized.
    /// @param name The name to check.
    /// @param operator The account requesting authorization.
    /// @return `true` if authorized.
    function canModifyName(bytes calldata name, address operator) external view returns (bool);

    /// @notice Find the owner for `name`.
    /// @param name The DNS-encoded name.
    /// @return The owner address or null if unowned or not found.
    function ownerOf(bytes calldata name) external view returns (address);
}

////////////////////////////////////////////////////////////////////////
// Permissioned Resolver
////////////////////////////////////////////////////////////////////////

/// @dev Interface selector: `0x8c2427cc`
interface IPermissionedResolver is IRecordResolver, IEnhancedAccessControl {
    ////////////////////////////////////////////////////////////////////////
    // Events
    ////////////////////////////////////////////////////////////////////////

    /// @notice Associate EAC resource with setter argument.
    /// @param resource The resource to associate.
    /// @param arg The setter argument.
    event ResourceArgument(uint256 indexed resource, bytes arg);

    ////////////////////////////////////////////////////////////////////////
    // Functions
    ////////////////////////////////////////////////////////////////////////

    /// @notice Authorize fine-grained permission to `account`.
    /// @param setter The ABI-encoded setter calldata to authorize.
    /// @param account The account to be authorize for role.
    /// @return `true` if an authorization was changed.
    function grantSetterRoles(bytes calldata setter, address account) external returns (bool);

    /// @notice Associate `name` with `targetNode`.
    /// @param sourceName The DNS-encoded name to link.
    /// @param targetNode The target namehash.
    function linkToNode(bytes calldata sourceName, bytes32 targetNode) external;

    /// @notice Associate `name` with `recordId`.
    /// @param sourceName The DNS-encoded name to link.
    /// @param recordId The record ID or 0 to unlink.
    function linkToRecord(bytes calldata sourceName, uint256 recordId) external;

    /// @notice Get the number of created records.
    function getRecordCount() external view returns (uint256);

    /// @notice Get the record linked to `node`.
    /// @param node The namehash to find.
    /// @return The record ID or 0 if not linked.
    function getRecordId(bytes32 node) external view returns (uint256);

    /// @notice Decode setter calldata into parts and corresponding role.
    /// @param setter The ABI-encoded setter calldata.
    /// @return arg The setter argument.
    /// @return resource The EAC resource.
    /// @return roleBitmap The corresponding role bit.
    function decodeSetter(bytes calldata setter)
        external
        pure
        returns (bytes memory arg, uint256 resource, uint256 roleBitmap);
}

/// @notice Interface for initializing a `PermissionedResolver`.
/// @dev Interface selector: `0x33cc44a0`
interface IPermissionedResolverInitializable {
    /// @notice Initialize the contract.
    /// @param grants Accounts and roles granted on root.
    /// @param calls The calldata that avoids permission checks.
    function initialize(Grant[] calldata grants, bytes[] calldata calls) external;
}

/// @dev Roles for PermissionedResolver.
library PermissionedResolverLib {
    /// @dev Nybble 0: authorizes setting address records. Root or argument.
    uint256 internal constant ROLE_SET_ADDRESS = 1 << 0;
    /// @dev Nybble 32: authorizes setting ROLE_SET_ADDRESS.
    uint256 internal constant ROLE_SET_ADDRESS_ADMIN = ROLE_SET_ADDRESS << 128;

    /// @dev Nybble 1: authorizes setting text records. Root or argument.
    uint256 internal constant ROLE_SET_TEXT = 1 << 4;
    /// @dev Nybble 33: authorizes setting ROLE_SET_TEXT.
    uint256 internal constant ROLE_SET_TEXT_ADMIN = ROLE_SET_TEXT << 128;

    /// @dev Nybble 2: authorizes setting the contenthash record. Root-only.
    uint256 internal constant ROLE_SET_CONTENTHASH = 1 << 8;
    /// @dev Nybble 34: authorizes setting ROLE_SET_CONTENTHASH.
    uint256 internal constant ROLE_SET_CONTENTHASH_ADMIN = ROLE_SET_CONTENTHASH << 128;

    /// @dev Nybble 3: authorizes setting ABI records. Root or argument.
    uint256 internal constant ROLE_SET_ABI = 1 << 12;
    /// @dev Nybble 35: authorizes setting ROLE_SET_ABI.
    uint256 internal constant ROLE_SET_ABI_ADMIN = ROLE_SET_ABI << 128;

    /// @dev Nybble 4: authorizes setting interface implementer records. Root or argument.
    uint256 internal constant ROLE_SET_INTERFACE = 1 << 16;
    /// @dev Nybble 36: authorizes setting ROLE_SET_INTERFACE.
    uint256 internal constant ROLE_SET_INTERFACE_ADMIN = ROLE_SET_INTERFACE << 128;

    /// @dev Nybble 5: authorizes setting the reverse name record. Root-only.
    uint256 internal constant ROLE_SET_NAME = 1 << 20;
    /// @dev Nybble 37: authorizes setting ROLE_SET_NAME.
    uint256 internal constant ROLE_SET_NAME_ADMIN = ROLE_SET_NAME << 128;

    /// @dev Nybble 6: authorizes setting data records. Root or argument.
    uint256 internal constant ROLE_SET_DATA = 1 << 24;
    /// @dev Nybble 38: authorizes setting ROLE_SET_DATA.
    uint256 internal constant ROLE_SET_DATA_ADMIN = ROLE_SET_DATA << 128;

    /// @dev Nybble 7: authorizes linking records. Root-only.
    uint256 internal constant ROLE_LINK = 1 << 28;
    /// @dev Nybble 39: authorizes setting ROLE_LINK.
    uint256 internal constant ROLE_LINK_ADMIN = ROLE_LINK << 128;

    /// @dev Nybble 30: authorizes contract naming. Root-only.
    uint256 internal constant ROLE_CAN_NAME = 1 << 120;
    /// @dev Nybble 62: authorizes setting ROLE_CAN_NAME.
    uint256 internal constant ROLE_CAN_NAME_ADMIN = ROLE_CAN_NAME << 128;

    /// @dev Nybble 31: authorizes UUPS proxy upgrades. Root-only.
    uint256 internal constant ROLE_UPGRADE = 1 << 124;
    /// @dev Nybble 63: authorizes setting ROLE_UPGRADE.
    uint256 internal constant ROLE_UPGRADE_ADMIN = ROLE_UPGRADE << 128;

    /// @dev Compute EAC resource from `string` argument.
    ///      Equivalent to `uint256(keccak256(abi.encodePacked(s)))`.
    function resource(string memory s) internal pure returns (uint256) {
        return uint256(keccak256(bytes(s)));
    }

    /// @dev Compute EAC resource from `uint256` argument.
    ///      Equivalent to `uint256(keccak256(abi.encodePacked(x)))`.
    function resource(uint256 x) internal pure returns (uint256 ret) {
        assembly {
            mstore(0, x)
            ret := keccak256(0, 32)
        }
    }

    /// @dev Compute EAC resource from `bytes4` argument.
    ///      Equivalent to `uint256(keccak256(abi.encodePacked(x)))`.
    function resource(bytes4 x) internal pure returns (uint256 ret) {
        assembly {
            mstore(0, x)
            ret := keccak256(0, 4)
        }
    }
}
