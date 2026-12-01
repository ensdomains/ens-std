// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";

import {IRegistryV1} from "../src/IRegistryV1.sol";
import {IERC165} from "../src/IStandards.sol";
import {IExtendedResolver} from "../src/IResolverProfiles.sol";
import {IRegistry, IOwnedRegistry} from "../src/IRegistry.sol";
import {LibResolution} from "../src/LibResolution.sol";
import {NameCoder} from "../src/NameCoder.sol";

contract MockRegistry {
    mapping(string => IRegistry) public subregistries;
    mapping(string => address) public resolvers;
    mapping(string => address) public owners;
    IRegistry parent;
    string parentLabel;
    bool public owned;
    bool public broken;

    function setOwned(bool x) external {
        owned = x;
    }

    function setBroken(bool x) external {
        broken = x;
    }

    function set(string memory label, IRegistry sub, address resolver, address owner) external {
        subregistries[label] = sub;
        resolvers[label] = resolver;
        owners[label] = owner;
    }

    function setParent(IRegistry p, string memory label) external {
        parent = p;
        parentLabel = label;
    }

    function getSubregistry(string calldata label) external view returns (IRegistry) {
        require(!broken, "broken");
        return subregistries[label];
    }

    function getResolver(string calldata label) external view returns (address) {
        require(!broken, "broken");
        return resolvers[label];
    }

    function getParent() external view returns (IRegistry, string memory) {
        require(!broken, "broken");
        return (parent, parentLabel);
    }

    function findOwner(string calldata label) external view returns (address) {
        return owners[label];
    }

    function supportsInterface(bytes4 x) external view returns (bool) {
        return x == type(IERC165).interfaceId || (owned && x == type(IOwnedRegistry).interfaceId);
    }
}

contract MockExtendedResolver {
    function supportsInterface(bytes4 x) external pure returns (bool) {
        return x == type(IERC165).interfaceId || x == type(IExtendedResolver).interfaceId;
    }
}

contract MockENSv1 {
    mapping(bytes32 => address) public resolver;

    function setResolver(bytes32 node, address r) external {
        resolver[node] = r;
    }
}

/// @dev External wrapper so reverts can be caught with `vm.expectRevert`.
contract LibResolutionHarness {
    function findResolverV1(IRegistryV1 registry, bytes memory name) external view returns (address, bytes32, uint256) {
        return LibResolution.findResolver(registry, name, 0);
    }

    function findResolver(IRegistry root, bytes memory name)
        external
        view
        returns (IRegistry, address, bytes32, uint256)
    {
        return LibResolution.findResolver(root, name, 0);
    }

    function findUnvalidatedResolver(IRegistry root, bytes memory name)
        external
        view
        returns (IRegistry, address, bytes32, uint256)
    {
        return LibResolution.findUnvalidatedResolver(root, name, 0);
    }
}

contract LibResolutionTest is Test {
    LibResolutionHarness h = new LibResolutionHarness();

    MockRegistry root = new MockRegistry();
    MockRegistry ethReg = new MockRegistry();
    MockRegistry testReg = new MockRegistry();
    address extResolver = address(new MockExtendedResolver());
    address plainResolver = makeAddr("plain");
    address ownerEth = makeAddr("ownerEth");
    address ownerTest = makeAddr("ownerTest");

    bytes constant ETH = "\x03eth\x00";
    bytes constant TEST_ETH = "\x04test\x03eth\x00";
    bytes constant SUB_TEST_ETH = "\x03sub\x04test\x03eth\x00";

    function setUp() external {
        // root -> eth -> test
        root.set("eth", IRegistry(address(ethReg)), extResolver, ownerEth);
        ethReg.set("test", IRegistry(address(testReg)), address(0), ownerTest);
        ethReg.setParent(IRegistry(address(root)), "eth");
        testReg.setParent(IRegistry(address(ethReg)), "test");
    }

    function _r(MockRegistry r) internal pure returns (IRegistry) {
        return IRegistry(address(r));
    }

    ////////////////////////////////////////////////////////////////////////
    // Deployments
    ////////////////////////////////////////////////////////////////////////

    function test_ENSV1() external pure {
        assertEq(address(LibResolution.ENSV1), 0x00000000000C2E074eC69A0dFb2997BA6C7d2e1e);
    }

    function test_ENSV2_byChain() external {
        vm.chainId(1);
        assertEq(address(LibResolution.rootRegistry()), address(LibResolution.ENSV2_MAINNET), "mainnet");
        vm.chainId(11155111);
        assertEq(address(LibResolution.rootRegistry()), address(LibResolution.ENSV2_SEPOLIA), "sepolia");
        vm.chainId(31337);
        assertEq(address(LibResolution.rootRegistry()), address(0), "unknown");
    }

    ////////////////////////////////////////////////////////////////////////
    // Token IDs
    ////////////////////////////////////////////////////////////////////////

    function test_withVersion() external pure {
        uint256 id = uint256(NameCoder.labelhash("test"));
        uint256 v7 = LibResolution.withVersion(id, 7);
        assertEq(uint32(v7), 7);
        assertEq(v7 >> 32, id >> 32);
        assertEq(LibResolution.withVersion(v7, 0), LibResolution.withVersion(id, 0));
        assertEq(LibResolution.withVersion(v7, 0) >> 32, id >> 32);
        assertEq(uint32(LibResolution.withVersion(v7, 0)), 0);
    }

    ////////////////////////////////////////////////////////////////////////
    // Resolvers
    ////////////////////////////////////////////////////////////////////////

    function test_findResolver_exact() external view {
        (IRegistry exact, address resolver, bytes32 node, uint256 offset) = h.findResolver(_r(root), ETH);
        assertEq(address(exact), address(ethReg));
        assertEq(resolver, extResolver);
        assertEq(node, NameCoder.ETH_NODE);
        assertEq(offset, 0);
    }

    function test_findResolver_wildcard() external view {
        (IRegistry exact, address resolver, bytes32 node, uint256 offset) = h.findResolver(_r(root), SUB_TEST_ETH);
        assertEq(address(exact), address(0)); // no registry for "sub"
        assertEq(resolver, extResolver); // inherited from "eth"
        assertEq(node, NameCoder.namehash(SUB_TEST_ETH, 0));
        assertEq(offset, 9); // offset of "eth"
    }

    function test_findResolver_wildcard_requiresExtended() external {
        root.set("eth", _r(ethReg), plainResolver, ownerEth);
        (, address resolver,,) = h.findResolver(_r(root), SUB_TEST_ETH);
        assertEq(resolver, address(0), "invalid");
        (, resolver,,) = h.findUnvalidatedResolver(_r(root), SUB_TEST_ETH);
        assertEq(resolver, plainResolver, "unvalidated");
        (, resolver,,) = h.findResolver(_r(root), ETH);
        assertEq(resolver, plainResolver, "exact");
    }

    function test_findResolver_nearestWins() external {
        testReg.set("sub", IRegistry(address(0)), plainResolver, address(0));
        (, address resolver,, uint256 offset) = h.findResolver(_r(root), SUB_TEST_ETH);
        assertEq(resolver, plainResolver);
        assertEq(offset, 0);
    }

    function test_findResolver_wrapsRevert() external {
        ethReg.setBroken(true);
        vm.expectRevert(
            abi.encodeWithSelector(
                LibResolution.ResolutionError.selector,
                address(ethReg),
                abi.encodeWithSignature("Error(string)", "broken")
            )
        );
        h.findResolver(_r(root), TEST_ETH);
    }

    function test_findResolver_v1() external {
        MockENSv1 v1 = new MockENSv1();
        bytes32 ethNode = NameCoder.ETH_NODE;
        v1.setResolver(ethNode, plainResolver);
        (address resolver, bytes32 node, uint256 offset) = h.findResolverV1(IRegistryV1(address(v1)), SUB_TEST_ETH);
        assertEq(resolver, plainResolver);
        assertEq(node, NameCoder.namehash(SUB_TEST_ETH, 0));
        assertEq(offset, 9);

        bytes32 testNode = NameCoder.namehash(TEST_ETH, 0);
        v1.setResolver(testNode, extResolver);
        (resolver,, offset) = h.findResolverV1(IRegistryV1(address(v1)), SUB_TEST_ETH);
        assertEq(resolver, extResolver);
        assertEq(offset, 4);
    }

    ////////////////////////////////////////////////////////////////////////
    // Registries
    ////////////////////////////////////////////////////////////////////////

    function test_findExactRegistry() external view {
        assertEq(address(LibResolution.findExactRegistry(_r(root), hex"00", 0)), address(root));
        assertEq(address(LibResolution.findExactRegistry(_r(root), TEST_ETH, 0)), address(testReg));
        assertEq(address(LibResolution.findExactRegistry(_r(root), SUB_TEST_ETH, 0)), address(0));
    }

    function test_findNearestRegistry() external view {
        (IRegistry registry, uint256 offset) = LibResolution.findNearestRegistry(_r(root), SUB_TEST_ETH, 0);
        assertEq(address(registry), address(testReg));
        assertEq(offset, 4);
    }

    function test_findParentRegistry() external view {
        assertEq(address(LibResolution.findParentRegistry(_r(root), TEST_ETH, 0)), address(ethReg));
        assertEq(address(LibResolution.findParentRegistry(_r(root), ETH, 0)), address(root));
        assertEq(address(LibResolution.findParentRegistry(_r(root), hex"00", 0)), address(0));
    }

    function test_findRegistries() external view {
        IRegistry[] memory v = LibResolution.findRegistries(_r(root), SUB_TEST_ETH, 0);
        assertEq(v.length, 4);
        assertEq(address(v[0]), address(0));
        assertEq(address(v[1]), address(testReg));
        assertEq(address(v[2]), address(ethReg));
        assertEq(address(v[3]), address(root));
    }

    function test_findCanonicalName() external view {
        assertEq(LibResolution.findCanonicalName(_r(root), _r(root)), hex"00");
        assertEq(LibResolution.findCanonicalName(_r(root), _r(testReg)), TEST_ETH);
        assertEq(LibResolution.findCanonicalName(_r(root), IRegistry(address(0))), "");
    }

    function test_findCanonicalName_wrongChild() external {
        MockRegistry imposter = new MockRegistry();
        imposter.setParent(_r(ethReg), "test"); // claims test.eth but eth -> testReg
        assertEq(LibResolution.findCanonicalName(_r(root), _r(imposter)), "");
    }

    function test_findCanonicalRegistry() external {
        assertEq(address(LibResolution.findCanonicalRegistry(_r(root), TEST_ETH)), address(testReg));
        testReg.setParent(IRegistry(address(0)), "");
        assertEq(address(LibResolution.findCanonicalRegistry(_r(root), TEST_ETH)), address(0));
    }

    ////////////////////////////////////////////////////////////////////////
    // Owners
    ////////////////////////////////////////////////////////////////////////

    function test_findOwner_requiresOwnedRegistry() external view {
        assertEq(LibResolution.findExactOwner(_r(root), ETH, 0), address(0));
    }

    function test_findExactOwner() external {
        root.setOwned(true);
        ethReg.setOwned(true);
        assertEq(LibResolution.findExactOwner(_r(root), ETH, 0), ownerEth);
        assertEq(LibResolution.findExactOwner(_r(root), TEST_ETH, 0), ownerTest);
        assertEq(LibResolution.findExactOwner(_r(root), SUB_TEST_ETH, 0), address(0));
    }

    function test_findNearestOwner() external {
        root.setOwned(true);
        ethReg.setOwned(true);
        (address owner, uint256 offset) = LibResolution.findNearestOwner(_r(root), SUB_TEST_ETH, 0);
        assertEq(owner, ownerTest);
        assertEq(offset, 4);
    }
}
