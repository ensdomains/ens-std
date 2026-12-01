// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IRegistryV1} from "./IRegistryV1.sol";
import {IExtendedResolver} from "./IResolverProfiles.sol";
import {IRegistry, IOwnedRegistry} from "./IRegistry.sol";
import {LibIntrospection} from "./LibIntrospection.sol";
import {NameCoder} from "./NameCoder.sol";

/// @dev ENS deployments and traversal helpers for the ENS registry tree — resolver lookup, registry
///      discovery, canonical name construction, and ancestry enumeration.
///
///      Traversal functions always take the registry as a parameter; the deployment constants are
///      only defaults, eg. `LibENS.findResolver(LibENS.ENSV2(), name, 0)`.
///
///      ENSv2: port of ensdomains/contracts-v2#post-audit-2
///             `contracts/src/universalResolver/libraries/LibResolution.sol` (formerly `LibRegistry`).
///      ENSv1: port of ensdomains/ens-contracts#staging
///             `contracts/universalResolver/RegistryUtils.sol` (see `findResolver(IRegistryV1,...)`).
///
///      Since ENSv2 registry operations invoke untrusted contracts, ALL reverts are wrapped in `ResolutionError`.
///
///      Traversal is iterative (root to leaf) via `NameCoder.labelOffsets()`, so there is no recursion depth limit.
///      The whole name is validated before any external call.
///
library LibENS {
    /// @notice `registry` reverted `errorData`.
    /// @dev Error selector: `0x4e8547e9`
    error ResolutionError(IRegistry registry, bytes errorData);

    ////////////////////////////////////////////////////////////////////////
    // Deployments
    ////////////////////////////////////////////////////////////////////////

    /// @dev The ENSv1 registry. Same address on mainnet and all testnets.
    IRegistryV1 internal constant ENSV1 = IRegistryV1(0x00000000000C2E074eC69A0dFb2997BA6C7d2e1e);

    /// @dev The ENSv2 root registry on mainnet (chain 1).
    IRegistry internal constant ENSV2_MAINNET = IRegistry(0x2553c09bE6447BeFfdB86FA622ad41fB8f77A91e);

    /// @dev The ENSv2 root registry on Sepolia (chain 11155111).
    IRegistry internal constant ENSV2_SEPOLIA = IRegistry(0xB458D6a3a77919449d03e7A6903C26827c1eC43f);

    /// @dev The ENSv2 root registry for the current chain, or null if unknown.
    ///      Prefer accepting the root as a constructor argument and using this only as a default,
    ///      so forks, devnets, and redeploys work without a library update.
    function ENSV2() internal view returns (IRegistry) {
        if (block.chainid == 1) return ENSV2_MAINNET;
        if (block.chainid == 11155111) return ENSV2_SEPOLIA;
        return IRegistry(address(0));
    }

    ////////////////////////////////////////////////////////////////////////
    // ENSv2: Token IDs (from LibLabel)
    ////////////////////////////////////////////////////////////////////////

    /// @dev Replace the lower 32-bits of `anyId` with `versionId`.
    ///      ENSv2 registries accept a labelhash, token ID, or resource interchangeably as `anyId`;
    ///      they share the upper 224 bits and differ only in the version suffix.
    ///      * `withVersion(anyId, 0)` is the canonical (unversioned) ID of the label.
    ///      Port of ensdomains/contracts-v2#post-audit-2 `contracts/src/utils/LibLabel.sol`.
    ///
    /// @param anyId The labelhash, token ID, or resource.
    /// @param versionId The version ID.
    ///
    /// @return The versioned ID.
    function withVersion(uint256 anyId, uint32 versionId) internal pure returns (uint256) {
        return anyId ^ uint32(anyId) ^ versionId;
    }

    ////////////////////////////////////////////////////////////////////////
    // ENSv1
    ////////////////////////////////////////////////////////////////////////

    /// @notice Find the resolver for `name[offset:]` in the ENSv1 registry.
    /// @dev Reverts `DNSDecodingFailed`.
    /// @param registry The ENSv1 registry.
    /// @param name The DNS-encoded name to search.
    /// @param offset The offset into `name` to begin the search.
    /// @return resolver The resolver, or null if not found.
    /// @return node The namehash of `name[offset:]`.
    /// @return resolverOffset The offset into `name` corresponding to `resolver`.
    function findResolver(IRegistryV1 registry, bytes memory name, uint256 offset)
        internal
        view
        returns (address resolver, bytes32 node, uint256 resolverOffset)
    {
        uint256[] memory v = NameCoder.labelOffsets(name, offset);
        for (uint256 i = v.length; i > 0;) {
            uint256 off = v[--i];
            bytes32 labelHash = NameCoder.labelhashAt(name, off);
            node = NameCoder.childhash(node, labelHash);
            address res = registry.resolver(node);
            if (res != address(0)) {
                resolver = res;
                resolverOffset = off;
            }
        }
    }

    ////////////////////////////////////////////////////////////////////////
    // ENSv2: Single Registry
    ////////////////////////////////////////////////////////////////////////

    /// @dev Call `IRegistry.getResolver(label)` and wrap revert in `ResolutionError`.
    function getResolver(IRegistry registry, string memory label) internal view returns (address) {
        try registry.getResolver(label) returns (address resolver) {
            return resolver;
        } catch (bytes memory err) {
            revert ResolutionError(registry, err);
        }
    }

    /// @dev Call `IRegistry.getSubregistry(label)` and wrap revert in `ResolutionError`.
    function getSubregistry(IRegistry registry, string memory label) internal view returns (IRegistry) {
        try registry.getSubregistry(label) returns (IRegistry subregistry) {
            return subregistry;
        } catch (bytes memory err) {
            revert ResolutionError(registry, err);
        }
    }

    /// @dev Call `IRegistry.getParent()` and wrap revert in `ResolutionError`.
    function getParent(IRegistry registry) internal view returns (IRegistry, string memory) {
        try registry.getParent() returns (IRegistry parent, string memory label) {
            return (parent, label);
        } catch (bytes memory err) {
            revert ResolutionError(registry, err);
        }
    }

    /// @dev Call `IOwnedRegistry.findOwner()` if supported and wrap revert in `ResolutionError`.
    function findOwner(IRegistry registry, string memory label) internal view returns (address) {
        if (!LibIntrospection.supportsInterface(address(registry), type(IOwnedRegistry).interfaceId)) {
            return address(0);
        }
        try IOwnedRegistry(address(registry)).findOwner(label) returns (address owner) {
            return owner;
        } catch (bytes memory err) {
            revert ResolutionError(registry, err);
        }
    }

    ////////////////////////////////////////////////////////////////////////
    // ENSv2: Resolvers
    ////////////////////////////////////////////////////////////////////////

    /// @dev Find the valid resolver address for `name[offset:]`.
    /// @param rootRegistry The root ENS registry.
    /// @param name The DNS-encoded name to search.
    /// @param offset The offset into `name` to begin the search.
    /// @return exactRegistry The exact registry or null if not exact.
    /// @return resolver The resolver or null if not found.
    /// @return node The namehash of `name[offset:]`.
    /// @return foundOffset The offset into `name` corresponding to `resolver`.
    function findResolver(IRegistry rootRegistry, bytes memory name, uint256 offset)
        internal
        view
        returns (IRegistry exactRegistry, address resolver, bytes32 node, uint256 foundOffset)
    {
        (exactRegistry, resolver, node, foundOffset) = findUnvalidatedResolver(rootRegistry, name, offset);
        resolver = validateResolver(resolver, foundOffset == offset);
    }

    /// @dev Check resolver for validity according to ENSIP-10.
    /// @param resolver The resolver to check.
    /// @param foundAtLeaf `true` if resolver was found for the complete name.
    /// @return Same resolver or null if not valid.
    function validateResolver(address resolver, bool foundAtLeaf) internal view returns (address) {
        return foundAtLeaf || LibIntrospection.supportsInterfaceUnchecked(resolver, type(IExtendedResolver).interfaceId)
            ? resolver
            : address(0);
    }

    /// @dev Find the resolver address for `name[offset:]`.
    /// @param rootRegistry The root ENS registry.
    /// @param name The DNS-encoded name to search.
    /// @param offset The offset into `name` to begin the search.
    /// @return exactRegistry The exact registry or null if not exact.
    /// @return resolver The resolver or null if not found.
    /// @return node The namehash of `name[offset:]`.
    /// @return foundOffset The offset into `name` corresponding to `resolver`.
    function findUnvalidatedResolver(IRegistry rootRegistry, bytes memory name, uint256 offset)
        internal
        view
        returns (IRegistry exactRegistry, address resolver, bytes32 node, uint256 foundOffset)
    {
        uint256[] memory v = NameCoder.labelOffsets(name, offset);
        exactRegistry = rootRegistry; // <root>
        for (uint256 i = v.length; i > 0;) {
            uint256 off = v[--i];
            bytes32 labelHash;
            // if there was a parent registry...
            if (address(exactRegistry) != address(0)) {
                string memory label = NameCoder.labelAt(name, off);
                labelHash = NameCoder.labelhash(label);
                // remember the resolver (if it exists)
                address res = getResolver(exactRegistry, label);
                if (res != address(0)) {
                    resolver = res;
                    foundOffset = off;
                }
                exactRegistry = getSubregistry(exactRegistry, label);
            } else {
                labelHash = NameCoder.labelhashAt(name, off);
            }
            node = NameCoder.childhash(node, labelHash); // update namehash
        }
    }

    ////////////////////////////////////////////////////////////////////////
    // ENSv2: Owners
    ////////////////////////////////////////////////////////////////////////

    /// @dev Find the owner for `name[offset:]`.
    /// @param rootRegistry The root ENS registry.
    /// @param name The DNS-encoded name to search.
    /// @param offset The offset into `name` to begin the search.
    /// @return The exact owner or null if unowned or not found.
    function findExactOwner(IRegistry rootRegistry, bytes memory name, uint256 offset) internal view returns (address) {
        (, address owner, uint256 foundOffset) = _findNearestOwner(rootRegistry, name, offset);
        return foundOffset == offset ? owner : address(0);
    }

    /// @dev Find the nearest owner for `name[offset:]`.
    /// @param rootRegistry The root ENS registry.
    /// @param name The DNS-encoded name to search.
    /// @param offset The offset into `name` to begin the search.
    /// @return owner The nearest owner or null if not found.
    /// @return foundOffset The offset into `name` such that `findExactOwner(name, foundOffset) == owner`.
    function findNearestOwner(IRegistry rootRegistry, bytes memory name, uint256 offset)
        internal
        view
        returns (address owner, uint256 foundOffset)
    {
        (, owner, foundOffset) = _findNearestOwner(rootRegistry, name, offset);
    }

    ////////////////////////////////////////////////////////////////////////
    // ENSv2: Registries
    ////////////////////////////////////////////////////////////////////////

    /// @dev Construct the canonical name for `registry`.
    /// @param rootRegistry The root ENS registry.
    /// @param registry The registry to name.
    /// @return name The DNS-encoded name or empty if not canonical.
    function findCanonicalName(IRegistry rootRegistry, IRegistry registry) internal view returns (bytes memory name) {
        if (address(registry) == address(0)) {
            return "";
        }
        for (;;) {
            if (address(registry) == address(rootRegistry)) {
                return abi.encodePacked(name, uint8(0)); // add terminator
            }
            (IRegistry parent, string memory label) = getParent(registry);
            if (address(parent) == address(0)) {
                return ""; // no canonical parent
            }
            IRegistry child = getSubregistry(parent, label);
            if (address(child) != address(registry)) {
                return ""; // wrong canonical child
            }
            name = abi.encodePacked(name, NameCoder.assertLabelSize(label), label); // reverts if invalid label
            registry = parent;
        }
    }

    /// @dev Find the registry for `name` and return it iff it is canonical for that name.
    /// @param rootRegistry The root ENS registry.
    /// @param name The DNS-encoded name.
    /// @return The canonical registry or null if not canonical.
    function findCanonicalRegistry(IRegistry rootRegistry, bytes memory name) internal view returns (IRegistry) {
        IRegistry registry = findExactRegistry(rootRegistry, name, 0);
        return address(registry) != address(0)
            && keccak256(findCanonicalName(rootRegistry, registry)) == keccak256(name)
            ? registry
            : IRegistry(address(0));
    }

    /// @dev Find the nearest registry for `name[offset:]`.
    /// @param rootRegistry The root ENS registry.
    /// @param name The DNS-encoded name to search.
    /// @param offset The offset into `name` to begin the search.
    /// @return registry The nearest registry or null if not found.
    /// @return registryOffset The offset into `name` that corresponds to `registry`.
    function findNearestRegistry(IRegistry rootRegistry, bytes memory name, uint256 offset)
        internal
        view
        returns (IRegistry registry, uint256 registryOffset)
    {
        uint256[] memory v = NameCoder.labelOffsets(name, offset);
        registry = rootRegistry; // <root>
        registryOffset = name.length - 1; // terminator
        if (address(registry) == address(0)) return (registry, registryOffset);
        for (uint256 i = v.length; i > 0;) {
            uint256 off = v[--i];
            string memory label = NameCoder.labelAt(name, off);
            IRegistry child = getSubregistry(registry, label);
            if (address(child) == address(0)) break; // chain broken
            registry = child;
            registryOffset = off;
        }
    }

    /// @dev Find the exact registry for `name[offset:]`.
    /// @param rootRegistry The root ENS registry.
    /// @param name The DNS-encoded name to search.
    /// @param offset The offset into `name` to begin the search.
    /// @return exactRegistry The registry corresponding to `name[offset:]` or null if not found.
    function findExactRegistry(IRegistry rootRegistry, bytes memory name, uint256 offset)
        internal
        view
        returns (IRegistry exactRegistry)
    {
        (IRegistry registry, uint256 next) = findNearestRegistry(rootRegistry, name, offset);
        if (next == offset) {
            exactRegistry = registry;
        }
    }

    /// @dev Find the parent registry for `name[offset:]`.
    /// @param rootRegistry The root ENS registry.
    /// @param name The DNS-encoded name to search.
    /// @param offset The offset into `name` to begin the search.
    /// @return parentRegistry The parent registry or null if not found.
    function findParentRegistry(IRegistry rootRegistry, bytes memory name, uint256 offset)
        internal
        view
        returns (IRegistry parentRegistry)
    {
        (bytes32 labelHash, uint256 next) = NameCoder.readLabelHash(name, offset);
        if (labelHash != bytes32(0)) {
            parentRegistry = findExactRegistry(rootRegistry, name, next);
        }
    }

    /// @dev Find all registries in the ancestry of `name`.
    /// @param rootRegistry The root ENS registry.
    /// @param name The DNS-encoded name.
    /// @param offset The offset into `name` to begin the search.
    /// @return registries Array of registries in label-order.
    function findRegistries(IRegistry rootRegistry, bytes memory name, uint256 offset)
        internal
        view
        returns (IRegistry[] memory registries)
    {
        uint256[] memory v = NameCoder.labelOffsets(name, offset);
        registries = new IRegistry[](1 + v.length);
        registries[v.length] = rootRegistry;
        for (uint256 i = v.length; i > 0;) {
            IRegistry parent = registries[i];
            if (address(parent) == address(0)) break; // rest are null
            string memory label = NameCoder.labelAt(name, v[--i]);
            registries[i] = getSubregistry(parent, label);
        }
    }

    ////////////////////////////////////////////////////////////////////////
    // Internals
    ////////////////////////////////////////////////////////////////////////

    /// @dev Find the nearest owner and the registry of `name[offset:]`.
    function _findNearestOwner(IRegistry rootRegistry, bytes memory name, uint256 offset)
        private
        view
        returns (IRegistry registry, address owner, uint256 foundOffset)
    {
        uint256[] memory v = NameCoder.labelOffsets(name, offset);
        registry = rootRegistry; // <root>
        foundOffset = name.length - 1; // terminator
        for (uint256 i = v.length; i > 0;) {
            if (address(registry) == address(0)) break;
            uint256 off = v[--i];
            string memory label = NameCoder.labelAt(name, off);
            address child = findOwner(registry, label);
            // if registry exists and has child owner
            if (child != address(0)) {
                owner = child; // remember
                foundOffset = off;
            }
            registry = getSubregistry(registry, label); // always get child
        }
    }
}
