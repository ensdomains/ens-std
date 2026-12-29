// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test, Vm} from "forge-std/Test.sol";

// one symbol from every file, all through the single import
import {
    IERC165,
    IERC1155,
    IERC7996,
    ITextResolver,
    IAddressSetter,
    ResolverFeatures,
    IEnhancedAccessControl,
    Grant,
    EACBaseRolesLib,
    IRegistry,
    IPermissionedRegistry,
    RegistryRolesLib,
    IPermissionedResolver,
    PermissionedResolverLib,
    IRegistryV1,
    IContractNamer,
    IContractName,
    EIP3668,
    OffchainLookup,
    ENSIP19,
    COIN_TYPE_ETH,
    LibIntrospection,
    NameCoder,
    LibResolution,
    ENSV1,
    ENSV2,
    ENSV2_MAINNET,
    ENSV2_SEPOLIA,
    IUniversalResolver,
    IUniversalResolverExtended,
    INormalizedUniversalResolverExtended,
    IENSIP15,
    UNIVERSAL_RESOLVER
} from "../src/ENS.sol";

contract UmbrellaTest is Test {
    function test_umbrella() external view {
        assertEq(type(IERC165).interfaceId, bytes4(0x01ffc9a7));
        assertEq(LibResolution.withVersion(1 << 32, 7), (1 << 32) | 7);
        assertEq(NameCoder.namehash(NameCoder.encode("eth"), 0), NameCoder.ETH_NODE);
        assertEq(RegistryRolesLib.ROLE_REGISTRAR, 1);
        assertEq(PermissionedResolverLib.ROLE_SET_ADDRESS, 1);
        assertEq(ResolverFeatures.SINGULAR, bytes4(keccak256("eth.ens.resolver.singular")));
        assertEq(EACBaseRolesLib.ALL_ROLES >> 252, 1);
        Grant memory g = Grant(address(1), 2);
        assertEq(g.roleBitmap, 2);
        assertTrue(
            (type(IERC1155).interfaceId ^ type(IERC7996).interfaceId ^ type(ITextResolver).interfaceId
                        ^ type(IAddressSetter).interfaceId ^ type(IEnhancedAccessControl).interfaceId
                        ^ type(IRegistry).interfaceId ^ type(IPermissionedRegistry).interfaceId
                        ^ type(IPermissionedResolver).interfaceId ^ type(IRegistryV1).interfaceId) != 0
        );
        assertEq(type(IContractNamer).interfaceId, bytes4(0x6f3ff726));
        assertEq(type(IContractName).interfaceId, bytes4(0x75d0c0dc));
        assertEq(ENSIP19.chainFromCoinType(COIN_TYPE_ETH), 1);
        assertEq(OffchainLookup.selector, bytes4(0x556f1830));
        EIP3668.Params memory p;
        assertEq(p.sender, address(0));
        assertFalse(LibIntrospection.supportsERC165(address(0)));
    }

    function test_ENSV1() external pure {
        assertEq(address(ENSV1), 0x00000000000C2E074eC69A0dFb2997BA6C7d2e1e);
    }

    function test_ENSV2_byChain() external {
        vm.chainId(1);
        assertEq(address(ENSV2()), address(ENSV2_MAINNET), "mainnet");
        assertEq(address(ENSV2_MAINNET), 0x2553c09bE6447BeFfdB86FA622ad41fB8f77A91e);
        vm.chainId(11155111);
        assertEq(address(ENSV2()), address(ENSV2_SEPOLIA), "sepolia");
        assertEq(address(ENSV2_SEPOLIA), 0xB458D6a3a77919449d03e7A6903C26827c1eC43f);
        vm.chainId(31337);
        assertEq(address(ENSV2()), address(0), "unknown");
    }

    function test_UNIVERSAL_RESOLVER() external pure {
        assertEq(address(UNIVERSAL_RESOLVER), 0xeEeEEEeE14D718C2B47D9923Deab1335E144EeEe);
        // typed as the extended interface; the normalized interfaces are reachable by casting
        IUniversalResolver base = UNIVERSAL_RESOLVER;
        INormalizedUniversalResolverExtended normalized =
            INormalizedUniversalResolverExtended(address(UNIVERSAL_RESOLVER));
        assertEq(address(base), address(normalized));
        assertEq(type(IENSIP15).interfaceId, bytes4(0x9f10f4b5));
        assertEq(type(IUniversalResolverExtended).interfaceId, bytes4(0x9e2af83e));
    }

    /// @dev Every `src/*.sol` file must be imported by the umbrella.
    function test_umbrella_complete() external view {
        string memory umbrella = vm.readFile("src/ENS.sol");
        Vm.DirEntry[] memory entries = vm.readDir("src");
        for (uint256 i; i < entries.length; i++) {
            string[] memory parts = vm.split(entries[i].path, "/");
            string memory file = parts[parts.length - 1];
            if (!vm.contains(file, ".sol") || keccak256(bytes(file)) == keccak256("ENS.sol")) continue;
            assertTrue(vm.contains(umbrella, string.concat("\"./", file, "\"")), file);
        }
    }
}
