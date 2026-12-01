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
    LibIntrospection,
    NameCoder,
    LibResolution
} from "../src/ENS.sol";

contract UmbrellaTest is Test {
    function test_umbrella() external view {
        assertEq(type(IERC165).interfaceId, bytes4(0x01ffc9a7));
        assertEq(address(LibResolution.ENSV1), 0x00000000000C2E074eC69A0dFb2997BA6C7d2e1e);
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
        assertFalse(LibIntrospection.supportsERC165(address(0)));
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
