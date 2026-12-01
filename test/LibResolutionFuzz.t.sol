// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";

import {IRegistryV1} from "../src/IRegistryV1.sol";
import {IERC165} from "../src/IStandards.sol";
import {IExtendedResolver} from "../src/IResolverProfiles.sol";
import {IRegistry, IOwnedRegistry} from "../src/IRegistry.sol";
import {LibResolution} from "../src/LibResolution.sol";
import {NameCoder} from "../src/NameCoder.sol";

/// @dev Shared seed + registry pool: every answer is a pure function of (seed, registry, label).
contract FuzzWorld {
    uint256 public seed;
    FuzzRegistry[] public pool;

    function setSeed(uint256 s) external {
        seed = s;
    }

    function add(FuzzRegistry r) external {
        pool.push(r);
    }

    function size() external view returns (uint256) {
        return pool.length;
    }

    function rand(address a, string memory label, string memory tag) external view returns (uint256) {
        return uint256(keccak256(abi.encode(seed, a, label, tag)));
    }

    /// @dev 1/3 null, otherwise a pool member (cycles are possible).
    function pick(uint256 h) external view returns (FuzzRegistry) {
        return h % 3 == 0 ? FuzzRegistry(address(0)) : pool[h % pool.length];
    }
}

contract FuzzRegistry {
    FuzzWorld immutable world;

    constructor(FuzzWorld w) {
        world = w;
    }

    function getSubregistry(string calldata label) external view returns (IRegistry) {
        return IRegistry(address(world.pick(world.rand(address(this), label, "sub"))));
    }

    /// @dev 1/2 null, 1/4 an EOA, 1/4 an extended resolver (pool[0]).
    function getResolver(string calldata label) external view returns (address) {
        uint256 h = world.rand(address(this), label, "res");
        if (h % 2 == 0) return address(0);
        return h % 4 == 1 ? address(uint160(h)) : address(world.pool(0));
    }

    function findOwner(string calldata label) external view returns (address) {
        uint256 h = world.rand(address(this), label, "own");
        return h % 2 == 0 ? address(0) : address(uint160(h));
    }

    function getParent() external view returns (IRegistry, string memory) {
        uint256 h = world.rand(address(this), "", "parent");
        return (IRegistry(address(world.pick(h))), h % 2 == 0 ? "a" : "b");
    }

    function supportsInterface(bytes4 x) external view returns (bool) {
        if (x == type(IERC165).interfaceId || x == type(IExtendedResolver).interfaceId) return true;
        if (x == type(IOwnedRegistry).interfaceId) return world.rand(address(this), "", "owned") % 2 == 0;
        return false;
    }
}

contract FuzzENSV1 {
    uint256 public seed;
    address immutable extended;

    constructor(address ext) {
        extended = ext;
    }

    function setSeed(uint256 s) external {
        seed = s;
    }

    /// @dev 2/3 null, 1/6 an EOA, 1/6 an extended resolver.
    function resolver(bytes32 node) external view returns (address) {
        uint256 h = uint256(keccak256(abi.encode(seed, node)));
        if (h % 3 != 0) return address(0);
        return h % 2 == 0 ? address(uint160(h)) : extended;
    }
}

/// @dev Fuzz `LibResolution` against a specification: for random names and random registry trees,
///      compute the expected answer with plain loops that query the mocks directly, then compare.
contract LibResolutionFuzzTest is Test {
    FuzzWorld world = new FuzzWorld();
    FuzzENSV1 ensV1;

    function setUp() external {
        for (uint256 i; i < 4; i++) {
            world.add(new FuzzRegistry(world));
        }
        ensV1 = new FuzzENSV1(address(world.pool(0))); // pool members are extended resolvers
    }

    ////////////////////////////////////////////////////////////////////////
    // Inputs
    ////////////////////////////////////////////////////////////////////////

    /// @dev Random name with 0-7 labels from a small alphabet, so registry answers repeat.
    function _name(uint256 seed) internal pure returns (bytes memory name) {
        uint256 n = seed % 8;
        name = hex"00";
        for (uint256 i; i < n; i++) {
            seed = uint256(keccak256(abi.encode(seed)));
            uint256 len = 1 + (seed % 3);
            bytes memory label = new bytes(len);
            for (uint256 j; j < len; j++) {
                label[j] = bytes1(uint8(0x61 + ((seed >> (8 * j)) % 3))); // a-c
            }
            name = abi.encodePacked(uint8(len), label, name);
        }
    }

    /// @dev Random label offset in `name`, or the terminator.
    function _offset(bytes memory name, uint256 seed) internal pure returns (uint256) {
        uint256[] memory v = NameCoder.labelOffsets(name, 0);
        uint256 k = seed % (v.length + 1);
        return k == v.length ? name.length - 1 : v[k];
    }

    function _setup(uint256 seed, uint8 rootIndex)
        internal
        returns (IRegistry root, bytes memory name, uint256 offset)
    {
        world.setSeed(seed);
        // 1/8 of runs use a null root
        root = rootIndex % 8 == 0 ? IRegistry(address(0)) : IRegistry(address(world.pool(rootIndex % world.size())));
        name = _name(seed);
        offset = _offset(name, seed >> 128);
    }

    ////////////////////////////////////////////////////////////////////////
    // Specification
    ////////////////////////////////////////////////////////////////////////

    /// @dev `anc[i]` = registry of label `i` (leaf-first), `anc[n]` = root; null below a missing subregistry.
    function _ancestry(IRegistry root, bytes memory name, uint256[] memory v)
        internal
        view
        returns (IRegistry[] memory anc)
    {
        anc = new IRegistry[](v.length + 1);
        anc[v.length] = root;
        for (uint256 i = v.length; i > 0; i--) {
            IRegistry parent = anc[i];
            anc[i - 1] = address(parent) == address(0)
                ? IRegistry(address(0))
                : parent.getSubregistry(NameCoder.labelAt(name, v[i - 1]));
        }
    }

    function _supports(address a, bytes4 x) internal view returns (bool) {
        if (a.code.length == 0) return false;
        try IERC165(a).supportsInterface(x) returns (bool ok) {
            return ok;
        } catch {
            return false;
        }
    }

    ////////////////////////////////////////////////////////////////////////
    // Properties
    ////////////////////////////////////////////////////////////////////////

    function testFuzz_findRegistries(uint256 seed, uint8 rootIndex) external {
        (IRegistry root, bytes memory name, uint256 offset) = _setup(seed, rootIndex);
        uint256[] memory v = NameCoder.labelOffsets(name, offset);
        IRegistry[] memory anc = _ancestry(root, name, v);
        IRegistry[] memory got = LibResolution.findRegistries(root, name, offset);
        assertEq(got.length, anc.length, "length");
        for (uint256 i; i < anc.length; i++) {
            assertEq(address(got[i]), address(anc[i]), "ancestry[i]");
        }
    }

    function testFuzz_registries(uint256 seed, uint8 rootIndex) external {
        (IRegistry root, bytes memory name, uint256 offset) = _setup(seed, rootIndex);
        uint256[] memory v = NameCoder.labelOffsets(name, offset);
        IRegistry[] memory anc = _ancestry(root, name, v);
        uint256 n = v.length;

        // nearest: the deepest non-null ancestor (chain is contiguous from the root)
        uint256 k = n;
        while (k > 0 && address(anc[k - 1]) != address(0)) k--;
        (IRegistry nearest, uint256 nearestOffset) = LibResolution.findNearestRegistry(root, name, offset);
        assertEq(address(nearest), address(anc[k]), "nearest");
        assertEq(nearestOffset, k == n ? name.length - 1 : v[k], "nearestOffset");

        assertEq(address(LibResolution.findExactRegistry(root, name, offset)), address(anc[0]), "exact");
        assertEq(
            address(LibResolution.findParentRegistry(root, name, offset)),
            n == 0 ? address(0) : address(anc[1]),
            "parent"
        );
    }

    function testFuzz_findResolver(uint256 seed, uint8 rootIndex) external {
        (IRegistry root, bytes memory name, uint256 offset) = _setup(seed, rootIndex);
        uint256[] memory v = NameCoder.labelOffsets(name, offset);
        IRegistry[] memory anc = _ancestry(root, name, v);

        // the deepest label whose parent registry exists and has a resolver for it
        address resolver;
        uint256 foundOffset;
        for (uint256 i = v.length; i > 0; i--) {
            IRegistry parent = anc[i];
            if (address(parent) == address(0)) break;
            address r = parent.getResolver(NameCoder.labelAt(name, v[i - 1]));
            if (r != address(0)) {
                resolver = r;
                foundOffset = v[i - 1];
            }
        }
        bytes32 node = NameCoder.namehash(name, offset);

        // ENSIP-10: a resolver found above the leaf must be an extended resolver
        address valid =
            foundOffset == offset || _supports(resolver, type(IExtendedResolver).interfaceId) ? resolver : address(0);
        (IRegistry exact, address res, bytes32 got, uint256 off) = LibResolution.findResolver(root, name, offset);
        assertEq(address(exact), address(anc[0]), "findResolver.exactRegistry");
        assertEq(res, valid, "findResolver.resolver");
        assertEq(got, node, "findResolver.node");
        assertEq(off, foundOffset, "findResolver.offset");
    }

    function testFuzz_findOwner(uint256 seed, uint8 rootIndex) external {
        (IRegistry root, bytes memory name, uint256 offset) = _setup(seed, rootIndex);
        uint256[] memory v = NameCoder.labelOffsets(name, offset);
        IRegistry[] memory anc = _ancestry(root, name, v);

        // the deepest label whose parent registry is an owned registry with an owner for it
        address owner;
        uint256 foundOffset = name.length - 1;
        for (uint256 i = v.length; i > 0; i--) {
            IRegistry parent = anc[i];
            if (address(parent) == address(0)) break;
            if (!_supports(address(parent), type(IOwnedRegistry).interfaceId)) continue;
            address o = IOwnedRegistry(address(parent)).findOwner(NameCoder.labelAt(name, v[i - 1]));
            if (o != address(0)) {
                owner = o;
                foundOffset = v[i - 1];
            }
        }

        (address got, uint256 off) = LibResolution.findNearestOwner(root, name, offset);
        assertEq(got, owner, "nearest.owner");
        assertEq(off, foundOffset, "nearest.offset");
        assertEq(LibResolution.findExactOwner(root, name, offset), foundOffset == offset ? owner : address(0), "exact");
    }

    function testFuzz_findResolver_v1(uint256 seed) external {
        ensV1.setSeed(seed);
        bytes memory name = _name(seed);
        uint256 offset = _offset(name, seed >> 128);
        uint256[] memory v = NameCoder.labelOffsets(name, offset);

        // the deepest node with a resolver
        address resolver;
        uint256 resolverOffset;
        for (uint256 i; i < v.length; i++) {
            address r = ensV1.resolver(NameCoder.namehash(name, v[i]));
            if (r != address(0)) {
                resolver = r;
                resolverOffset = v[i];
                break;
            }
        }

        // ENSIP-10: a resolver found above the leaf must be an extended resolver
        address valid = resolverOffset == offset || _supports(resolver, type(IExtendedResolver).interfaceId)
            ? resolver
            : address(0);

        (address res, bytes32 node, uint256 off) = LibResolution.findResolver(IRegistryV1(address(ensV1)), name, offset);
        assertEq(res, valid, "resolver");
        assertEq(node, NameCoder.namehash(name, offset), "node");
        assertEq(off, resolverOffset, "offset");
    }
}
