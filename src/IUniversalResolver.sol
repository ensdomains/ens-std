// SPDX-License-Identifier: MIT
pragma solidity >=0.8.4;

/// @dev All UniversalResolver interfaces in one file.
///
///      `IUniversalResolver`: ensdomains/ens-contracts#staging `contracts/universalResolver/IUniversalResolver.sol`
///      (the base that ENSv2 extends; identical at the ens-contracts commit pinned by contracts-v2).
///      The rest: ensdomains/contracts-v2#post-audit-2 `contracts/src/universalResolver/interfaces/`.
///
///      Hierarchy:
///
///          IUniversalResolver
///          └── IUniversalResolverExtended
///          INormalizedUniversalResolver (uses IENSIP15)
///          └── INormalizedUniversalResolverExtended
///
///      The deployed UniversalResolver (`UNIVERSAL_RESOLVER` in `ENS.sol`) implements all four.

////////////////////////////////////////////////////////////////////////
// Base
////////////////////////////////////////////////////////////////////////

/// @notice Interface for the UniversalResolver.
/// @dev Interface selector: `0x6cd2d09b`
///      (upstream documents `0xcd191b34`, which omits `findResolver()`)
interface IUniversalResolver {
    /// @notice A resolver could not be found for the supplied name.
    /// @dev Error selector: `0x77209fe8`
    error ResolverNotFound(bytes name);

    /// @notice The resolver is not a contract.
    /// @dev Error selector: `0x1e9535f2`
    error ResolverNotContract(bytes name, address resolver);

    /// @notice The resolver did not respond.
    /// @dev Error selector: `0x7b1c461b`
    error UnsupportedResolverProfile(bytes4 selector);

    /// @notice The resolver returned an error.
    /// @dev Error selector: `0x95c0c752`
    error ResolverError(bytes errorData);

    /// @notice The resolved address from reverse resolution does not match the supplied address.
    /// @dev Error selector: `0xef9c03ce`
    error ReverseAddressMismatch(string primary, bytes primaryAddress);

    /// @notice An HTTP error occurred on a resolving gateway.
    /// @dev Error selector: `0x01800152`
    error HttpError(uint16 status, string message);

    /// @notice Find the resolver address for `name`.
    ///         Does not perform any validity checks on the resolver.
    /// @param name The name to search.
    /// @return resolver The found resolver, or null if not found.
    /// @return node The namehash of `name`.
    /// @return resolverOffset The offset into `name` corresponding to `resolver`.
    function findResolver(bytes memory name)
        external
        view
        returns (address resolver, bytes32 node, uint256 resolverOffset);

    /// @notice Performs ENS forward resolution for the supplied name and data.
    ///         Caller should enable EIP-3668.
    /// @param name The DNS-encoded name to resolve.
    /// @param data The ABI-encoded resolver calldata.
    ///             For a multicall, encode as `multicall(bytes[])`.
    /// @return result The ABI-encoded response for the calldata.
    ///                For a multicall, the results are encoded as `(bytes[])`.
    /// @return resolver The resolver that was used to resolve the name.
    function resolve(bytes calldata name, bytes calldata data)
        external
        view
        returns (bytes memory result, address resolver);

    /// @notice Performs ENS primary name resolution for the supplied address and coin type, as specified in ENSIP-19.
    ///         Caller should enable EIP-3668.
    /// @param lookupAddress The byte-encoded address to resolve.
    /// @param coinType The coin type of the address to resolve.
    /// @return primary The verified primary name, or null if not set.
    /// @return resolver The resolver that was used to resolve the primary name.
    /// @return reverseResolver The resolver that was used to resolve the reverse name.
    function reverse(bytes calldata lookupAddress, uint256 coinType)
        external
        view
        returns (string memory primary, address resolver, address reverseResolver);
}

/// @dev Interface selector: `0x9e2af83e`
interface IUniversalResolverExtended is IUniversalResolver {
    /// @notice A valid resolver and its relevant properties.
    struct ResolverInfo {
        bytes name; // dns-encoded name (safe to decode)
        uint256 offset; // byte offset into name used for resolver
        bytes32 node; // namehash(name)
        address resolver;
        bool extended; // IExtendedResolver
    }

    /// @notice Returns a valid resolver for `name` or reverts.
    /// @param name The DNS-encoded name to search.
    /// @return info The valid resolver information.
    function requireResolver(bytes calldata name) external view returns (ResolverInfo memory info);

    /// @notice Invoke a specific resolver.
    /// @param resolver The resolver address.
    /// @param name The DNS-encoded name to resolve.
    /// @param data The ABI-encoded resolver calldata.
    /// @param gateways The list of batch gateway URLs to use.
    /// @return The ABI-encoded response for the calldata.
    function resolveWithResolver(address resolver, bytes calldata name, bytes calldata data, string[] calldata gateways)
        external
        view
        returns (bytes memory);

    /// @notice Performs ENS forward resolution for the supplied name and data.
    ///         Caller should enable EIP-3668.
    /// @param name The DNS-encoded name to resolve.
    /// @param data The ABI-encoded resolver calldata.
    /// @param gateways The list of batch gateway URLs to use.
    /// @return result The ABI-encoded response for the calldata.
    /// @return resolver The resolver that was used to resolve the name.
    function resolveWithGateways(bytes calldata name, bytes calldata data, string[] calldata gateways)
        external
        view
        returns (bytes memory result, address resolver);

    /// @notice Performs ENS primary resolution for the supplied address and coin type.
    ///         Caller should enable EIP-3668.
    /// @param lookupAddress The input address.
    /// @param coinType The coin type.
    /// @param gateways The list of batch gateway URLs to use.
    /// @return primary The resolved primary name.
    /// @return resolver The resolver address for primary name.
    /// @return reverseResolver The resolver address for the reverse name.
    function reverseWithGateways(bytes calldata lookupAddress, uint256 coinType, string[] calldata gateways)
        external
        view
        returns (string memory primary, address resolver, address reverseResolver);
}

////////////////////////////////////////////////////////////////////////
// Normalization (ENSIP-15)
////////////////////////////////////////////////////////////////////////

/// @dev Interface selector: `0x9f10f4b5`
interface IENSIP15 {
    /// @notice Label cannot be normalized.
    /// @dev Error selector: `0xb9954af7`
    error CannotNormalize(string label);

    /// @notice Normalize a label according to ENSIP-15.
    /// @param label The label to normalize.
    /// @return The normalized label.
    function normalize(string calldata label) external view returns (string memory);
}

/// @notice Interface for ENSv2-specific `UniversalResolver`.
/// @dev Interface selector: `0xfe0badd6`
interface INormalizedUniversalResolver {
    /// @notice Primary name was not normalized.
    /// @dev Error selector: `0x28c6aa0c`
    error PrimaryNameNotNormalized(string primary);

    /// @notice Input name was not normalized; resolved normalized name instead.
    /// @dev Error selector: `0x2dba1353`
    error NormalizationChangedName(bytes normalizedName, bytes result, address resolver);

    /// @notice Performs ENS forward resolution for the supplied name and data.
    ///         Caller should enable EIP-3668.
    ///         Reverts `NormalizationChangedName`.
    /// @param name DNS-encoded name to resolve.
    /// @param data The ABI-encoded resolver calldata.
    /// @param ensip15 ENSIP-15 Normalization implementation.
    /// @return result The ABI-encoded response for the calldata.
    /// @return resolver The resolver that was used to resolve the name.
    function resolveWithNormalization(bytes calldata name, bytes calldata data, IENSIP15 ensip15)
        external
        view
        returns (bytes memory result, address resolver);

    /// @notice Performs ENS primary resolution for the supplied address and coin type.
    ///         Caller should enable EIP-3668.
    ///         Reverts `PrimaryNameNotNormalized`.
    /// @param lookupAddress The input address.
    /// @param coinType The coin type.
    /// @param ensip15 ENSIP-15 Normalization implementation.
    /// @return primary The resolved normalized primary name.
    /// @return resolver The resolver address for primary name.
    /// @return reverseResolver The resolver address for the reverse name.
    function reverseWithNormalization(bytes calldata lookupAddress, uint256 coinType, IENSIP15 ensip15)
        external
        view
        returns (string memory primary, address resolver, address reverseResolver);

    /// @notice Normalize a name according to ENSIP-15.
    /// @param name DNS-encoded name to normalize.
    /// @param ensip15 ENSIP-15 Normalization implementation.
    /// @return wasNormalized `true` if `name` was already normalized.
    /// @return normalizedName Normalized DNS-encoded name.
    function normalize(bytes calldata name, IENSIP15 ensip15)
        external
        view
        returns (bool wasNormalized, bytes memory normalizedName);

    /// @notice Return `true` if ENSv2 otherwise ENSv1.
    function isENSv2() external view returns (bool);
}

/// @notice Interface for advanced `UniversalResolver` functionality.
/// @dev Interface selector: `0x17cd12d9`
interface INormalizedUniversalResolverExtended is INormalizedUniversalResolver {
    /// @notice Performs ENS normalization and forward resolution for the supplied name and data.
    ///         `bytes32 node` is automatically replaced in calldata.
    /// @dev Caller should enable EIP-3668.
    ///      Reverts `NormalizationChangedName` if `inputName` was not normalized.
    /// @param name DNS-encoded name to resolve.
    /// @param data The ABI-encoded resolver calldata.
    /// @param gateways The list of batch gateway URLs to use.
    /// @param ensip15 ENSIP-15 Normalization implementation.
    /// @return result The ABI-encoded response for the calldata.
    /// @return resolver The resolver that was used to resolve the name.
    function resolveWithGatewaysAndNormalization(
        bytes calldata name,
        bytes calldata data,
        string[] calldata gateways,
        IENSIP15 ensip15
    ) external view returns (bytes memory result, address resolver);

    /// @notice Performs ENS primary resolution for the supplied address and coin type.
    ///         Reverts `PrimaryNameNotNormalized` if the primary name is not normalized.
    /// @dev Caller should enable EIP-3668.
    /// @param lookupAddress The input address.
    /// @param coinType The coin type.
    /// @param gateways The list of batch gateway URLs to use.
    /// @param ensip15 ENSIP-15 Normalization implementation.
    /// @return primary The resolved primary name.
    /// @return resolver The resolver address for primary name.
    /// @return reverseResolver The resolver address for the reverse name.
    function reverseWithGatewaysAndNormalization(
        bytes calldata lookupAddress,
        uint256 coinType,
        string[] calldata gateways,
        IENSIP15 ensip15
    ) external view returns (string memory primary, address resolver, address reverseResolver);
}
