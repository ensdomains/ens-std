// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";

import {ENSIP19, CHAIN_ID_ETH, COIN_TYPE_ETH, COIN_TYPE_DEFAULT} from "../src/ENSIP19.sol";

contract ENSIP19Test is Test {
    function test_chainFromCoinType() external pure {
        assertEq(ENSIP19.chainFromCoinType(COIN_TYPE_ETH), CHAIN_ID_ETH, "eth");
        assertEq(ENSIP19.chainFromCoinType(0x80002105), 8453, "base");
        assertEq(ENSIP19.chainFromCoinType(COIN_TYPE_DEFAULT), 0, "default");
        assertEq(ENSIP19.chainFromCoinType(0), 0, "btc");
        assertEq(ENSIP19.chainFromCoinType(501), 0, "sol");
        assertEq(ENSIP19.chainFromCoinType(type(uint32).max), type(uint32).max >> 1, "largest evm");
        assertEq(ENSIP19.chainFromCoinType(1 << 32), 0, "above range");
        assertEq(ENSIP19.chainFromCoinType((1 << 32) | 0x80002105), 0, "no truncation");
        assertEq(ENSIP19.chainFromCoinType(type(uint256).max), 0, "max");
    }

    function test_coinTypeFromChain() external pure {
        assertEq(ENSIP19.coinTypeFromChain(CHAIN_ID_ETH), COIN_TYPE_ETH, "eth");
        assertEq(ENSIP19.coinTypeFromChain(8453), 0x80002105, "base");
        assertEq(ENSIP19.coinTypeFromChain(0), COIN_TYPE_DEFAULT, "default");
    }

    function test_isEVMCoinType() external pure {
        assertTrue(ENSIP19.isEVMCoinType(COIN_TYPE_ETH), "eth");
        assertTrue(ENSIP19.isEVMCoinType(COIN_TYPE_DEFAULT), "default");
        assertTrue(ENSIP19.isEVMCoinType(0x80002105), "base");
        assertFalse(ENSIP19.isEVMCoinType(0), "btc");
        assertFalse(ENSIP19.isEVMCoinType(1 << 32), "above range");
    }

    /// @dev Every chain ID in range survives a round trip and yields an EVM coin type.
    function testFuzz_roundtrip(uint32 chainId) external pure {
        chainId = uint32(bound(chainId, 0, COIN_TYPE_DEFAULT - 1));
        uint256 coinType = ENSIP19.coinTypeFromChain(chainId);
        assertEq(ENSIP19.chainFromCoinType(coinType), chainId);
        assertTrue(ENSIP19.isEVMCoinType(coinType));
    }

    /// @dev Chain IDs without an EVM coin type never produce one, so they can't alias another chain.
    function testFuzz_coinTypeFromChain_outOfRange(uint32 chainId) external pure {
        chainId = uint32(bound(chainId, COIN_TYPE_DEFAULT, type(uint32).max));
        assertFalse(ENSIP19.isEVMCoinType(ENSIP19.coinTypeFromChain(chainId)));
    }

    /// @dev Specification: 60, or exactly the 32-bit values with the top bit set.
    function testFuzz_isEVMCoinType(uint256 coinType, uint8 shift) external pure {
        coinType >>= shift; // cover small values too
        assertEq(ENSIP19.isEVMCoinType(coinType), coinType == 60 || coinType >> 31 == 1);
    }
}
