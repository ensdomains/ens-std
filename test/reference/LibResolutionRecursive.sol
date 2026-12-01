// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IRegistryV1} from "../../src/IRegistryV1.sol";
import {IERC165} from "../../src/IStandards.sol";
import {IExtendedResolver} from "../../src/IResolverProfiles.sol";
import {IRegistry, IOwnedRegistry} from "../../src/IRegistry.sol";
import {NameCoder} from "../../src/NameCoder.sol";

/// @dev REFERENCE ONLY (pre-iterator snapshot, used for differential tests). Recursive traversal helpers for the ENS registry tree — resolver lookup, registry
///      discovery, canonical name construction, and ancestry enumeration.
///
///      ENSv2: port of ensdomains/contracts-v2#post-audit-2
///             `contracts/src/universalResolver/libraries/LibResolution.sol` (formerly `LibRegistry`).
///      ENSv1: port of ensdomains/ens-contracts#staging
///             `contracts/universalResolver/RegistryUtils.sol` (see `findResolver(IRegistryV1,...)`).
///
///      Since ENSv2 registry operations invoke untrusted contracts, ALL reverts are wrapped in `ResolutionError`.
///
library LibResolutionRecursive {
    /// @notice `registry` reverted `errorData`.
    /// @dev Error selector: `0x4e8547e9`
    error ResolutionError(IRegistry registry, bytes errorData);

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
        (bytes32 labelHash, uint256 next) = RefLabels.readLabelHash(name, offset);
        if (labelHash != bytes32(0)) {
            (address parentResolver, bytes32 parentNode, uint256 parentOffset) = findResolver(registry, name, next);
            node = NameCoder.childhash(parentNode, labelHash);
            resolver = registry.resolver(node);
            return resolver != address(0) ? (resolver, node, offset) : (parentResolver, node, parentOffset);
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
        if (!_supportsInterface(address(registry), type(IOwnedRegistry).interfaceId)) {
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
    /// @param root The root ENS registry.
    /// @param name The DNS-encoded name to search.
    /// @param offset The offset into `name` to begin the search.
    /// @return exactRegistry The exact registry or null if not exact.
    /// @return resolver The resolver or null if not found.
    /// @return node The namehash of `name[offset:]`.
    /// @return foundOffset The offset into `name` corresponding to `resolver`.
    function findResolver(IRegistry root, bytes memory name, uint256 offset)
        internal
        view
        returns (IRegistry exactRegistry, address resolver, bytes32 node, uint256 foundOffset)
    {
        (exactRegistry, resolver, node, foundOffset) = findUnvalidatedResolver(root, name, offset);
        resolver = validateResolver(resolver, foundOffset == offset);
    }

    /// @dev Check resolver for validity according to ENSIP-10.
    /// @param resolver The resolver to check.
    /// @param foundAtLeaf `true` if resolver was found for the complete name.
    /// @return Same resolver or null if not valid.
    function validateResolver(address resolver, bool foundAtLeaf) internal view returns (address) {
        return foundAtLeaf || _supportsInterfaceUnchecked(resolver, type(IExtendedResolver).interfaceId)
            ? resolver
            : address(0);
    }

    /// @dev Find the resolver address for `name[offset:]`.
    /// @param root The root ENS registry.
    /// @param name The DNS-encoded name to search.
    /// @param offset The offset into `name` to begin the search.
    /// @return exactRegistry The exact registry or null if not exact.
    /// @return resolver The resolver or null if not found.
    /// @return node The namehash of `name[offset:]`.
    /// @return foundOffset The offset into `name` corresponding to `resolver`.
    function findUnvalidatedResolver(IRegistry root, bytes memory name, uint256 offset)
        internal
        view
        returns (IRegistry exactRegistry, address resolver, bytes32 node, uint256 foundOffset)
    {
        (string memory label, uint256 next) = RefLabels.extractLabel(name, offset);
        // supply <root> if end of name
        if (bytes(label).length == 0) {
            return (root, address(0), bytes32(0), 0);
        }
        // lookup parent name
        (exactRegistry, resolver, node, foundOffset) = findUnvalidatedResolver(root, name, next);
        // if there was a parent registry...
        if (address(exactRegistry) != address(0)) {
            // remember the resolver (if it exists)
            address res = getResolver(exactRegistry, label);
            if (res != address(0)) {
                resolver = res;
                foundOffset = offset;
            }
            exactRegistry = getSubregistry(exactRegistry, label);
        }
        node = NameCoder.childhash(node, NameCoder.labelhash(label)); // update namehash
    }

    ////////////////////////////////////////////////////////////////////////
    // ENSv2: Owners
    ////////////////////////////////////////////////////////////////////////

    /// @dev Find the owner for `name[offset:]`.
    /// @param root The root ENS registry.
    /// @param name The DNS-encoded name to search.
    /// @param offset The offset into `name` to begin the search.
    /// @return The exact owner or null if unowned or not found.
    function findExactOwner(IRegistry root, bytes memory name, uint256 offset) internal view returns (address) {
        (, address owner, uint256 foundOffset) = _findNearestOwner(root, name, offset);
        return foundOffset == offset ? owner : address(0);
    }

    /// @dev Find the nearest owner for `name[offset:]`.
    /// @param root The root ENS registry.
    /// @param name The DNS-encoded name to search.
    /// @param offset The offset into `name` to begin the search.
    /// @return owner The nearest owner or null if not found.
    /// @return foundOffset The offset into `name` such that `findExactOwner(name, foundOffset) == owner`.
    function findNearestOwner(IRegistry root, bytes memory name, uint256 offset)
        internal
        view
        returns (address owner, uint256 foundOffset)
    {
        (, owner, foundOffset) = _findNearestOwner(root, name, offset);
    }

    ////////////////////////////////////////////////////////////////////////
    // ENSv2: Registries
    ////////////////////////////////////////////////////////////////////////

    /// @dev Construct the canonical name for `registry`.
    /// @param root The root ENS registry.
    /// @param registry The registry to name.
    /// @return name The DNS-encoded name or empty if not canonical.
    function findCanonicalName(IRegistry root, IRegistry registry) internal view returns (bytes memory name) {
        if (address(registry) == address(0)) {
            return "";
        }
        for (;;) {
            if (address(registry) == address(root)) {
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
    /// @param root The root ENS registry.
    /// @param name The DNS-encoded name.
    /// @return The canonical registry or null if not canonical.
    function findCanonicalRegistry(IRegistry root, bytes memory name) internal view returns (IRegistry) {
        IRegistry registry = findExactRegistry(root, name, 0);
        return address(registry) != address(0) && keccak256(findCanonicalName(root, registry)) == keccak256(name)
            ? registry
            : IRegistry(address(0));
    }

    /// @dev Find the nearest registry for `name[offset:]`.
    /// @param root The root ENS registry.
    /// @param name The DNS-encoded name to search.
    /// @param offset The offset into `name` to begin the search.
    /// @return registry The nearest registry or null if not found.
    /// @return registryOffset The offset into `name` that corresponds to `registry`.
    function findNearestRegistry(IRegistry root, bytes memory name, uint256 offset)
        internal
        view
        returns (IRegistry registry, uint256 registryOffset)
    {
        (string memory label, uint256 next) = RefLabels.extractLabel(name, offset);
        if (bytes(label).length == 0) {
            return (root, offset);
        }
        (registry, registryOffset) = findNearestRegistry(root, name, next);
        // if registry exists and is the parent
        if (address(registry) != address(0) && registryOffset == next) {
            IRegistry child = getSubregistry(registry, label); // get child
            if (address(child) != address(0)) {
                registry = child; // remember
                registryOffset = offset;
            }
        }
    }

    /// @dev Find the exact registry for `name[offset:]`.
    /// @param root The root ENS registry.
    /// @param name The DNS-encoded name to search.
    /// @param offset The offset into `name` to begin the search.
    /// @return exactRegistry The registry corresponding to `name[offset:]` or null if not found.
    function findExactRegistry(IRegistry root, bytes memory name, uint256 offset)
        internal
        view
        returns (IRegistry exactRegistry)
    {
        (IRegistry registry, uint256 next) = findNearestRegistry(root, name, offset);
        if (next == offset) {
            exactRegistry = registry;
        }
    }

    /// @dev Find the parent registry for `name[offset:]`.
    /// @param root The root ENS registry.
    /// @param name The DNS-encoded name to search.
    /// @param offset The offset into `name` to begin the search.
    /// @return parentRegistry The parent registry or null if not found.
    function findParentRegistry(IRegistry root, bytes memory name, uint256 offset)
        internal
        view
        returns (IRegistry parentRegistry)
    {
        (bytes32 labelHash, uint256 next) = RefLabels.readLabelHash(name, offset);
        if (labelHash != bytes32(0)) {
            parentRegistry = findExactRegistry(root, name, next);
        }
    }

    /// @dev Find all registries in the ancestry of `name`.
    /// @param root The root ENS registry.
    /// @param name The DNS-encoded name.
    /// @param offset The offset into `name` to begin the search.
    /// @return registries Array of registries in label-order.
    function findRegistries(IRegistry root, bytes memory name, uint256 offset)
        internal
        view
        returns (IRegistry[] memory registries)
    {
        registries = new IRegistry[](1 + NameCoder.countLabels(name, offset));
        registries[registries.length - 1] = root;
        _findRegistries(name, offset, registries, 0);
    }

    ////////////////////////////////////////////////////////////////////////
    // Internals
    ////////////////////////////////////////////////////////////////////////

    /// @dev Recursive function for finding the nearest owner.
    function _findNearestOwner(IRegistry root, bytes memory name, uint256 offset)
        private
        view
        returns (IRegistry parent, address owner, uint256 foundOffset)
    {
        (string memory label, uint256 next) = RefLabels.extractLabel(name, offset);
        if (bytes(label).length == 0) {
            return (root, address(0), offset);
        }
        (parent, owner, foundOffset) = _findNearestOwner(root, name, next);
        if (address(parent) != address(0)) {
            address child = findOwner(parent, label);
            // if registry exists and has child owner
            if (child != address(0)) {
                owner = child; // remember
                foundOffset = offset;
            }
            parent = getSubregistry(parent, label); // always get child
        }
    }

    /// @dev Recursive function for building ancestry.
    function _findRegistries(bytes memory name, uint256 offset, IRegistry[] memory registries, uint256 index)
        private
        view
        returns (IRegistry registry)
    {
        (string memory label, uint256 nextOffset) = RefLabels.extractLabel(name, offset);
        if (bytes(label).length == 0) {
            return registries[registries.length - 1];
        }
        registry = _findRegistries(name, nextOffset, registries, index + 1);
        if (address(registry) != address(0)) {
            registry = getSubregistry(registry, label);
            registries[index] = registry;
        }
    }

    /// @dev Equivalent to OpenZeppelin `ERC165Checker.supportsInterface()`.
    function _supportsInterface(address account, bytes4 interfaceId) private view returns (bool) {
        return _supportsInterfaceUnchecked(account, type(IERC165).interfaceId)
            && !_supportsInterfaceUnchecked(account, 0xffffffff) && _supportsInterfaceUnchecked(account, interfaceId);
    }

    /// @dev Equivalent to OpenZeppelin `ERC165Checker.supportsERC165InterfaceUnchecked()`.
    function _supportsInterfaceUnchecked(address account, bytes4 interfaceId) private view returns (bool) {
        bytes memory encodedParams = abi.encodeCall(IERC165.supportsInterface, (interfaceId));
        bool success;
        uint256 returnSize;
        uint256 returnValue;
        assembly ("memory-safe") {
            success := staticcall(30000, account, add(encodedParams, 0x20), mload(encodedParams), 0x00, 0x20)
            returnSize := returndatasize()
            returnValue := mload(0x00)
        }
        return success && returnSize >= 0x20 && returnValue > 0;
    }
}

/// @dev REFERENCE ONLY: recursive `NameCoder` functions (pre-iterator snapshot).
library NameCoderRecursive {
    function namehash(bytes memory name, uint256 offset) internal pure returns (bytes32 hash) {
        (hash, offset) = RefLabels.readLabelHash(name, offset);
        if (hash != bytes32(0)) {
            hash = NameCoder.childhash(namehash(name, offset), hash);
        }
    }

    function matchSuffix(bytes memory name, uint256 offset, bytes32 nodeSuffix)
        internal
        pure
        returns (bool matched, bytes32 node, uint256 prevOffset, uint256 matchOffset)
    {
        (bytes32 labelHash, uint256 next) = RefLabels.readLabelHash(name, offset);
        if (labelHash != bytes32(0)) {
            (matched, node, prevOffset, matchOffset) = matchSuffix(name, next, nodeSuffix);
            if (node == nodeSuffix) {
                matched = true;
                prevOffset = offset;
                matchOffset = next;
            }
            node = NameCoder.childhash(node, labelHash);
        }
        if (node == nodeSuffix) {
            matched = true;
            prevOffset = matchOffset = offset;
        }
    }
}

/// @dev REFERENCE ONLY: the removed `NameCoder.extractLabel()` / `readLabelHash()` (validate + read).
library RefLabels {
    function readLabelHash(bytes memory name, uint256 offset)
        internal
        pure
        returns (bytes32 labelHash, uint256 nextOffset)
    {
        uint8 size;
        (size, nextOffset) = NameCoder.nextLabel(name, offset);
        if (size > 0) labelHash = NameCoder.labelhashAt(name, offset);
    }

    function extractLabel(bytes memory name, uint256 offset)
        internal
        pure
        returns (string memory label, uint256 nextOffset)
    {
        uint8 size;
        (size, nextOffset) = NameCoder.nextLabel(name, offset);
        label = size > 0 ? NameCoder.labelAt(name, offset) : "";
    }
}
