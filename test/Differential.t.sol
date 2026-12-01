// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";

import {IRegistryV1} from "../src/IRegistryV1.sol";
import {IERC165} from "../src/IStandards.sol";
import {IExtendedResolver} from "../src/IResolverProfiles.sol";
import {IRegistry, IOwnedRegistry} from "../src/IRegistry.sol";
import {LibResolution} from "../src/LibResolution.sol";
import {NameCoder} from "../src/NameCoder.sol";

import {LibResolutionRecursive, NameCoderRecursive} from "./reference/LibResolutionRecursive.sol";

/// @dev Shared seed + registry pool, so every registry's answers are a pure function of (seed, registry, label).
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

    function getResolver(string calldata label) external view returns (address) {
        uint256 h = world.rand(address(this), label, "res");
        if (h % 2 == 0) return address(0);
        // half the resolvers are extended (deployed mock), half are EOAs
        return h % 4 == 1 ? address(uint160(h)) : address(world.pool(0).extended());
    }

    function extended() external view returns (address) {
        return address(this); // pool[0] doubles as an extended resolver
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

contract FuzzENS {
    uint256 public seed;

    function setSeed(uint256 s) external {
        seed = s;
    }

    function resolver(bytes32 node) external view returns (address) {
        uint256 h = uint256(keccak256(abi.encode(seed, node)));
        return h % 3 == 0 ? address(uint160(h)) : address(0);
    }
}

contract DifferentialTest is Test {
    FuzzWorld world = new FuzzWorld();
    FuzzENS ensV1 = new FuzzENS();

    function setUp() external {
        for (uint256 i; i < 4; i++) {
            world.add(new FuzzRegistry(world));
        }
    }

    /// @dev Random name with 0-7 labels; small alphabet so registry answers repeat.
    function _name(uint256 seed) internal pure returns (bytes memory name, uint256[] memory offsets) {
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
        offsets = NameCoder.labelOffsets(name, 0);
    }

    function _offset(bytes memory name, uint256[] memory offsets, uint256 seed) internal pure returns (uint256) {
        uint256 k = seed % (offsets.length + 1);
        return k == offsets.length ? name.length - 1 : offsets[k];
    }

    function testFuzz_namehash(uint256 seed) external pure {
        (bytes memory name, uint256[] memory offsets) = _name(seed);
        uint256 offset = _offset(name, offsets, seed >> 128);
        assertEq(NameCoder.namehash(name, offset), NameCoderRecursive.namehash(name, offset));
    }

    function testFuzz_matchSuffix(uint256 seed, uint256 seed2) external pure {
        (bytes memory name, uint256[] memory offsets) = _name(seed);
        uint256 offset = _offset(name, offsets, seed2);
        bytes32 suffix = seed2 % 4 == 0
            ? bytes32(seed2)  // no match
            : NameCoder.namehash(name, _offset(name, offsets, seed2 >> 64));
        (bool a0, bytes32 a1, uint256 a2, uint256 a3) = NameCoder.matchSuffix(name, offset, suffix);
        (bool b0, bytes32 b1, uint256 b2, uint256 b3) = NameCoderRecursive.matchSuffix(name, offset, suffix);
        assertEq(a0, b0, "matched");
        assertEq(a1, b1, "node");
        assertEq(a2, b2, "prevOffset");
        assertEq(a3, b3, "matchOffset");
    }

    function testFuzz_findResolver_v1(uint256 seed) external {
        ensV1.setSeed(seed);
        (bytes memory name, uint256[] memory offsets) = _name(seed);
        uint256 offset = _offset(name, offsets, seed >> 128);
        (address a0, bytes32 a1, uint256 a2) = LibResolution.findResolver(IRegistryV1(address(ensV1)), name, offset);
        (address b0, bytes32 b1, uint256 b2) =
            LibResolutionRecursive.findResolver(IRegistryV1(address(ensV1)), name, offset);
        assertEq(a0, b0, "resolver");
        assertEq(a1, b1, "node");
        assertEq(a2, b2, "offset");
    }

    function testFuzz_v2(uint256 seed, uint8 rootIndex) external {
        world.setSeed(seed);
        IRegistry root = IRegistry(address(world.pool(rootIndex % world.size())));
        (bytes memory name, uint256[] memory offsets) = _name(seed);
        uint256 offset = _offset(name, offsets, seed >> 128);

        {
            (IRegistry a0, address a1, bytes32 a2, uint256 a3) = LibResolution.findResolver(root, name, offset);
            (IRegistry b0, address b1, bytes32 b2, uint256 b3) = LibResolutionRecursive.findResolver(root, name, offset);
            assertEq(address(a0), address(b0), "findResolver.exactRegistry");
            assertEq(a1, b1, "findResolver.resolver");
            assertEq(a2, b2, "findResolver.node");
            assertEq(a3, b3, "findResolver.offset");
        }
        {
            (IRegistry a0, address a1, bytes32 a2, uint256 a3) =
                LibResolution.findUnvalidatedResolver(root, name, offset);
            (IRegistry b0, address b1, bytes32 b2, uint256 b3) =
                LibResolutionRecursive.findUnvalidatedResolver(root, name, offset);
            assertEq(address(a0), address(b0), "findUnvalidatedResolver.exactRegistry");
            assertEq(a1, b1, "findUnvalidatedResolver.resolver");
            assertEq(a2, b2, "findUnvalidatedResolver.node");
            assertEq(a3, b3, "findUnvalidatedResolver.offset");
        }
        {
            (IRegistry a0, uint256 a1) = LibResolution.findNearestRegistry(root, name, offset);
            (IRegistry b0, uint256 b1) = LibResolutionRecursive.findNearestRegistry(root, name, offset);
            assertEq(address(a0), address(b0), "findNearestRegistry.registry");
            assertEq(a1, b1, "findNearestRegistry.offset");
        }
        assertEq(
            address(LibResolution.findExactRegistry(root, name, offset)),
            address(LibResolutionRecursive.findExactRegistry(root, name, offset)),
            "findExactRegistry"
        );
        assertEq(
            address(LibResolution.findParentRegistry(root, name, offset)),
            address(LibResolutionRecursive.findParentRegistry(root, name, offset)),
            "findParentRegistry"
        );
        // NOTE: findCanonicalRegistry() is excluded: it is unchanged, and a self-consistent `getParent()` cycle
        // (possible in this world) makes `findCanonicalName()` loop until out of gas in both implementations.
        {
            IRegistry[] memory a = LibResolution.findRegistries(root, name, offset);
            IRegistry[] memory b = LibResolutionRecursive.findRegistries(root, name, offset);
            assertEq(a.length, b.length, "findRegistries.length");
            for (uint256 i; i < a.length; i++) {
                assertEq(address(a[i]), address(b[i]), "findRegistries[i]");
            }
        }
        assertEq(
            LibResolution.findExactOwner(root, name, offset),
            LibResolutionRecursive.findExactOwner(root, name, offset),
            "findExactOwner"
        );
        {
            (address a0, uint256 a1) = LibResolution.findNearestOwner(root, name, offset);
            (address b0, uint256 b1) = LibResolutionRecursive.findNearestOwner(root, name, offset);
            assertEq(a0, b0, "findNearestOwner.owner");
            assertEq(a1, b1, "findNearestOwner.offset");
        }
    }

    function test_v2_nullRoot() external view {
        bytes memory name = "\x01a\x01b\x00";
        (IRegistry r, uint256 off) = LibResolution.findNearestRegistry(IRegistry(address(0)), name, 0);
        (IRegistry r2, uint256 off2) = LibResolutionRecursive.findNearestRegistry(IRegistry(address(0)), name, 0);
        assertEq(address(r), address(r2));
        assertEq(off, off2);
        assertEq(LibResolution.findRegistries(IRegistry(address(0)), name, 0).length, 3);
    }
}
