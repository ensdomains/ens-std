// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {
    IUniversalResolver,
    IUniversalResolverExtended,
    IENSIP15,
    INormalizedUniversalResolver,
    INormalizedUniversalResolverExtended
} from "../src/IUniversalResolver.sol";
import {IRegistryV1} from "../src/IRegistryV1.sol";

import {IEnhancedAccessControl, IEACGrantInitializable} from "../src/IEnhancedAccessControl.sol";
import {
    IRecordResolver,
    IPermissionedResolver,
    IPermissionedResolverInitializable,
    ISharedResolver
} from "../src/IRecordResolver.sol";
import {IContractNamer, IContractName} from "../src/IContractNamer.sol";
import {
    IRegistry,
    IOwnedRegistry,
    ITemporalRegistry,
    IERC1155Singleton,
    ITokenizedRegistry,
    IStandardRegistry,
    IUnsafeTransferable,
    IRegistryURIRenderer,
    IPermissionedRegistry,
    IWrapperRegistry,
    IWrapperRegistryInitializable
} from "../src/IRegistry.sol";
import {
    IExtendedResolver,
    IExtendedDNSResolver,
    ICompositeResolver,
    IVerifiableResolver,
    IMulticallable,
    IAddrResolver,
    IAddressResolver,
    IHasAddressResolver,
    ITextResolver,
    IContentHashResolver,
    IABIResolver,
    IPubkeyResolver,
    INameResolver,
    IInterfaceResolver,
    IDataResolver,
    ISupportedDataKeys,
    IDNSRecordResolver,
    IDNSZoneResolver,
    IVersionableResolver,
    IABISetter,
    IAddressSetter,
    IContenthashSetter,
    IDataSetter,
    IInterfaceSetter,
    INameSetter,
    ITextSetter
} from "../src/IResolverProfiles.sol";
import {IERC165, IERC1155, IERC1155MetadataURI, IERC7996} from "../src/IStandards.sol";

/// @dev Asserts every documented `Interface selector` matches the compiled interface ID.
contract InterfaceIdsTest is Test {
    function test_IEnhancedAccessControl() external pure {
        assertEq(type(IEnhancedAccessControl).interfaceId, bytes4(0x0132e43d));
    }

    function test_IEACGrantInitializable() external pure {
        assertEq(type(IEACGrantInitializable).interfaceId, bytes4(0x37cb53a8));
    }

    function test_IRecordResolver() external pure {
        assertEq(type(IRecordResolver).interfaceId, bytes4(0x00000000));
    }

    function test_IPermissionedResolver() external pure {
        assertEq(type(IPermissionedResolver).interfaceId, bytes4(0x8c2427cc));
    }

    function test_ISharedResolver() external pure {
        assertEq(type(ISharedResolver).interfaceId, bytes4(0xfa89c1e0));
    }

    function test_IPermissionedResolverInitializable() external pure {
        assertEq(type(IPermissionedResolverInitializable).interfaceId, bytes4(0x33cc44a0));
    }

    function test_IRegistry() external pure {
        assertEq(type(IRegistry).interfaceId, bytes4(0x51f67f40));
    }

    function test_IOwnedRegistry() external pure {
        assertEq(type(IOwnedRegistry).interfaceId, bytes4(0x63560a8e));
    }

    function test_ITemporalRegistry() external pure {
        assertEq(type(ITemporalRegistry).interfaceId, bytes4(0x6f537c72));
    }

    function test_IERC1155Singleton() external pure {
        assertEq(type(IERC1155Singleton).interfaceId, bytes4(0x6352211e));
    }

    function test_ITokenizedRegistry() external pure {
        assertEq(type(ITokenizedRegistry).interfaceId, bytes4(0x91b3c037));
    }

    function test_IStandardRegistry() external pure {
        assertEq(type(IStandardRegistry).interfaceId, bytes4(0xb844ab6c));
    }

    function test_IUnsafeTransferable() external pure {
        assertEq(type(IUnsafeTransferable).interfaceId, bytes4(0x35aee916));
    }

    function test_IContractName() external pure {
        assertEq(type(IContractName).interfaceId, bytes4(0x75d0c0dc));
    }

    function test_IContractNamer() external pure {
        assertEq(type(IContractNamer).interfaceId, bytes4(0x6f3ff726));
    }

    function test_IRegistryURIRenderer() external pure {
        assertEq(type(IRegistryURIRenderer).interfaceId, bytes4(0x6c55e19b));
    }

    function test_IPermissionedRegistry() external pure {
        assertEq(type(IPermissionedRegistry).interfaceId, bytes4(0xc18bd555));
    }

    function test_IWrapperRegistry() external pure {
        assertEq(type(IWrapperRegistry).interfaceId, bytes4(0xf5586a0b));
    }

    function test_IWrapperRegistryInitializable() external pure {
        assertEq(type(IWrapperRegistryInitializable).interfaceId, bytes4(0x6910e334));
    }

    function test_IExtendedResolver() external pure {
        assertEq(type(IExtendedResolver).interfaceId, bytes4(0x9061b923));
    }

    function test_IExtendedDNSResolver() external pure {
        assertEq(type(IExtendedDNSResolver).interfaceId, bytes4(0x8ef98a7e));
    }

    function test_ICompositeResolver() external pure {
        assertEq(type(ICompositeResolver).interfaceId, bytes4(0xeea330f9));
    }

    function test_IVerifiableResolver() external pure {
        assertEq(type(IVerifiableResolver).interfaceId, bytes4(0xed57d294));
    }

    function test_IMulticallable() external pure {
        assertEq(type(IMulticallable).interfaceId, bytes4(0x4fbf0433));
    }

    function test_IAddrResolver() external pure {
        assertEq(type(IAddrResolver).interfaceId, bytes4(0x3b3b57de));
    }

    function test_IAddressResolver() external pure {
        assertEq(type(IAddressResolver).interfaceId, bytes4(0xf1cb7e06));
    }

    function test_IHasAddressResolver() external pure {
        assertEq(type(IHasAddressResolver).interfaceId, bytes4(0x32f111d7));
    }

    function test_ITextResolver() external pure {
        assertEq(type(ITextResolver).interfaceId, bytes4(0x59d1d43c));
    }

    function test_IContentHashResolver() external pure {
        assertEq(type(IContentHashResolver).interfaceId, bytes4(0xbc1c58d1));
    }

    function test_IABIResolver() external pure {
        assertEq(type(IABIResolver).interfaceId, bytes4(0x2203ab56));
    }

    function test_IPubkeyResolver() external pure {
        assertEq(type(IPubkeyResolver).interfaceId, bytes4(0xc8690233));
    }

    function test_INameResolver() external pure {
        assertEq(type(INameResolver).interfaceId, bytes4(0x691f3431));
    }

    function test_IInterfaceResolver() external pure {
        assertEq(type(IInterfaceResolver).interfaceId, bytes4(0x124a319c));
    }

    function test_IDataResolver() external pure {
        assertEq(type(IDataResolver).interfaceId, bytes4(0xecbfada3));
    }

    function test_ISupportedDataKeys() external pure {
        assertEq(type(ISupportedDataKeys).interfaceId, bytes4(0x29fb1892));
    }

    function test_IDNSRecordResolver() external pure {
        assertEq(type(IDNSRecordResolver).interfaceId, bytes4(0xa8fa5682));
    }

    function test_IDNSZoneResolver() external pure {
        assertEq(type(IDNSZoneResolver).interfaceId, bytes4(0x5c98042b));
    }

    function test_IVersionableResolver() external pure {
        assertEq(type(IVersionableResolver).interfaceId, bytes4(0xd700ff33));
    }

    function test_IABISetter() external pure {
        assertEq(type(IABISetter).interfaceId, bytes4(0xd26f550e));
    }

    function test_IAddressSetter() external pure {
        assertEq(type(IAddressSetter).interfaceId, bytes4(0xb4436dde));
    }

    function test_IContenthashSetter() external pure {
        assertEq(type(IContenthashSetter).interfaceId, bytes4(0xc5d7badd));
    }

    function test_IDataSetter() external pure {
        assertEq(type(IDataSetter).interfaceId, bytes4(0xeb4b73bb));
    }

    function test_IInterfaceSetter() external pure {
        assertEq(type(IInterfaceSetter).interfaceId, bytes4(0x9ce8c375));
    }

    function test_INameSetter() external pure {
        assertEq(type(INameSetter).interfaceId, bytes4(0x0ce0112a));
    }

    function test_ITextSetter() external pure {
        assertEq(type(ITextSetter).interfaceId, bytes4(0xc7279f88));
    }

    function test_IERC165() external pure {
        assertEq(type(IERC165).interfaceId, bytes4(0x01ffc9a7));
    }

    function test_IERC1155() external pure {
        assertEq(type(IERC1155).interfaceId, bytes4(0xd9b67a26));
    }

    function test_IERC1155MetadataURI() external pure {
        assertEq(type(IERC1155MetadataURI).interfaceId, bytes4(0x0e89341c));
    }

    function test_IERC7996() external pure {
        assertEq(type(IERC7996).interfaceId, bytes4(0x582de3e7));
    }

    function test_IRegistryV1() external pure {
        assertEq(type(IRegistryV1).interfaceId, bytes4(0x6990ff78));
    }

    function test_IUniversalResolver() external pure {
        assertEq(type(IUniversalResolver).interfaceId, bytes4(0x6cd2d09b));
    }

    function test_IUniversalResolverExtended() external pure {
        assertEq(type(IUniversalResolverExtended).interfaceId, bytes4(0x9e2af83e));
    }

    function test_IENSIP15() external pure {
        assertEq(type(IENSIP15).interfaceId, bytes4(0x9f10f4b5));
    }

    function test_INormalizedUniversalResolver() external pure {
        assertEq(type(INormalizedUniversalResolver).interfaceId, bytes4(0xfe0badd6));
    }

    function test_INormalizedUniversalResolverExtended() external pure {
        assertEq(type(INormalizedUniversalResolverExtended).interfaceId, bytes4(0x17cd12d9));
    }
}
