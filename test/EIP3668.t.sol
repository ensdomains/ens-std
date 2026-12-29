// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";

import {EIP3668, OffchainLookup} from "../src/EIP3668.sol";

contract EIP3668Harness {
    function lookup(EIP3668.Params memory p) external pure {
        revert OffchainLookup(p.sender, p.urls, p.callData, p.callbackFunction, p.extraData);
    }

    /// @dev Expects revert data including the selector, like a contract catching a resolver's revert.
    function decodeRevert(bytes calldata err) external pure returns (EIP3668.Params memory) {
        return EIP3668.decode(err[4:]);
    }

    function decode(bytes memory v) external pure returns (EIP3668.Params memory) {
        return EIP3668.decode(v);
    }
}

contract EIP3668Test is Test {
    EIP3668Harness h = new EIP3668Harness();

    function test_selector() external pure {
        assertEq(OffchainLookup.selector, bytes4(0x556f1830));
        assertEq(OffchainLookup.selector, bytes4(keccak256("OffchainLookup(address,string[],bytes,bytes4,bytes)")));
    }

    /// @dev Revert with `OffchainLookup`, catch it, and decode the same arguments.
    function testFuzz_catchAndDecode(
        address sender,
        string[] memory urls,
        bytes memory callData,
        bytes4 callbackFunction,
        bytes memory extraData
    ) external view {
        EIP3668.Params memory p = EIP3668.Params(sender, urls, callData, callbackFunction, extraData);
        try h.lookup(p) {
            revert("expected OffchainLookup");
        } catch (bytes memory err) {
            assertEq(bytes4(err), OffchainLookup.selector);
            assertEq(abi.encode(h.decodeRevert(err)), abi.encode(p));
        }
    }

    function test_decode_revert_malformed() external {
        vm.expectRevert();
        h.decode("");
        vm.expectRevert();
        h.decode(hex"1234");
    }
}
