// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";

import {IERC165, IERC7996} from "../src/IStandards.sol";
import {LibIntrospection} from "../src/LibIntrospection.sol";
import {ResolverFeatures} from "../src/IResolverProfiles.sol";

/// @dev Supports ERC-165 and one feature. Solidity's ABI decoder reverts if a `bytes4` argument has dirty padding.
contract Supporter is IERC165, IERC7996 {
    function supportsInterface(bytes4 x) external pure returns (bool) {
        return x == type(IERC165).interfaceId || x == type(IERC7996).interfaceId;
    }

    function supportsFeature(bytes4 x) external pure returns (bool) {
        return x == ResolverFeatures.RESOLVE_MULTICALL;
    }
}

/// @dev Answers every call with fixed returndata.
contract Raw {
    bytes data;
    bool fail;

    constructor(bytes memory v, bool f) {
        data = v;
        fail = f;
    }

    fallback() external {
        bytes memory v = data;
        bool f = fail;
        assembly {
            if f { revert(add(v, 32), mload(v)) }
            return(add(v, 32), mload(v))
        }
    }
}

contract GasBurner {
    fallback() external {
        while (true) {}
    }
}

contract LibIntrospectionTest is Test {
    address supporter = address(new Supporter());

    /// @dev Leave `size` bytes in the returndata buffer, like an earlier call would.
    function _setReturnDataSize(uint256 size) internal {
        Raw r = new Raw(new bytes(size), false);
        (bool ok,) = address(r).staticcall("");
        uint256 n;
        assembly {
            n := returndatasize()
        }
        assertTrue(ok);
        assertEq(n, size, "returndatasize");
    }

    function _raw(bytes memory v) internal returns (address) {
        return address(new Raw(v, false));
    }

    ////////////////////////////////////////////////////////////////////////
    // ens-contracts #588 regressions
    ////////////////////////////////////////////////////////////////////////

    /// @dev Low-order bits of a `bytes4` on the stack may be dirty; the target must receive clean calldata.
    function testFuzz_dirtyId(uint224 dirt) external view {
        bytes4 feature = ResolverFeatures.RESOLVE_MULTICALL;
        bytes4 iface = type(IERC165).interfaceId;
        assembly {
            feature := or(feature, dirt)
            iface := or(iface, dirt)
        }
        assertTrue(LibIntrospection.supportsFeatureUnchecked(supporter, feature), "feature");
        assertTrue(LibIntrospection.supportsInterfaceUnchecked(supporter, iface), "interface");
    }

    /// @dev Constants from `bytes4(keccak256(...))`, as every caller writes them.
    function test_resolverFeature() external view {
        assertTrue(LibIntrospection.supportsFeatureUnchecked(supporter, ResolverFeatures.RESOLVE_MULTICALL));
        assertFalse(LibIntrospection.supportsFeatureUnchecked(supporter, ResolverFeatures.SINGULAR));
    }

    /// @dev A valid answer must count even if the previous call returned nothing.
    function test_returnSize_notStale_supported() external {
        _setReturnDataSize(0);
        bool ok = LibIntrospection.supportsFeatureUnchecked(supporter, ResolverFeatures.RESOLVE_MULTICALL);
        assertTrue(ok);
    }

    /// @dev No answer must not count even if the previous call returned a full word.
    function test_returnSize_notStale_unsupported() external {
        address empty = _raw("");
        address eoa = makeAddr("eoa");
        _setReturnDataSize(32);
        bool a = LibIntrospection.supportsFeatureUnchecked(eoa, ResolverFeatures.RESOLVE_MULTICALL);
        _setReturnDataSize(32);
        bool b = LibIntrospection.supportsFeatureUnchecked(empty, ResolverFeatures.RESOLVE_MULTICALL);
        assertFalse(a, "eoa");
        assertFalse(b, "empty");
    }

    ////////////////////////////////////////////////////////////////////////
    // Specification
    ////////////////////////////////////////////////////////////////////////

    /// @dev Supported iff the call succeeds and returns at least one word, the first being nonzero.
    function testFuzz_returndata(bytes memory v, bool fail) external {
        address target = address(new Raw(v, fail));
        bool expected = !fail && v.length >= 32 && bytes32(v) != 0;
        assertEq(LibIntrospection.supportsFeatureUnchecked(target, 0x12345678), expected, "feature");
        assertEq(LibIntrospection.supportsInterfaceUnchecked(target, 0x12345678), expected, "interface");
    }

    function test_calldata() external {
        address target = makeAddr("target");
        vm.expectCall(target, abi.encodeCall(IERC7996.supportsFeature, (0x12345678)));
        LibIntrospection.supportsFeatureUnchecked(target, 0x12345678);
        vm.expectCall(target, abi.encodeCall(IERC165.supportsInterface, (0x12345678)));
        LibIntrospection.supportsInterfaceUnchecked(target, 0x12345678);
    }

    function test_supportsInterface() external {
        assertTrue(LibIntrospection.supportsERC165(supporter));
        assertTrue(LibIntrospection.supportsInterface(supporter, type(IERC7996).interfaceId));
        assertFalse(LibIntrospection.supportsInterface(supporter, 0x12345678));
        // answers `true` to everything, including 0xffffffff: not ERC-165
        address yes = _raw(abi.encode(true));
        assertTrue(LibIntrospection.supportsInterfaceUnchecked(yes, 0x12345678));
        assertFalse(LibIntrospection.supportsERC165(yes));
        assertFalse(LibIntrospection.supportsInterface(yes, 0x12345678));
    }

    /// @dev A hostile target can burn at most the 30k stipend.
    function test_gasLimit() external {
        address target = address(new GasBurner());
        uint256 g = gasleft();
        assertFalse(LibIntrospection.supportsFeatureUnchecked(target, 0x12345678));
        assertLt(g - gasleft(), 40_000);
    }
}
