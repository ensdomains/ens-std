// SPDX-License-Identifier: MIT
pragma solidity >=0.8.4;

/// @dev Coin type helpers from ENSIP-19 (https://docs.ens.domains/ensip/19).
///
///      Source: ensdomains/ens-contracts#staging `contracts/utils/ENSIP19.sol`, coin type functions only.
///      `coinTypeFromChain()`: ensdomains/ens-contracts#feat/coin-type-from-chain (PR 562, not merged yet).
///
///      The reverse name functions (`reverseName()`, `parse()`, `parseNamespace()`) are not included:
///      use `UNIVERSAL_RESOLVER.reverse()` to look up primary names.

/// @dev The chain ID of Ethereum mainnet.
uint32 constant CHAIN_ID_ETH = 1;

/// @dev The coin type of Ethereum mainnet (SLIP-44).
uint256 constant COIN_TYPE_ETH = 60;

/// @dev The default EVM coin type: the fallback address for any EVM chain.
uint256 constant COIN_TYPE_DEFAULT = 1 << 31; // 0x8000_0000

/// @dev Library for converting between coin types and EVM chain IDs.
///
///      | Chain     | Chain ID | Coin Type                           |
///      | --------- | -------- | ----------------------------------- |
///      | Ethereum  | `1`      | `60` (`COIN_TYPE_ETH`)              |
///      | default   | `0`      | `0x80000000` (`COIN_TYPE_DEFAULT`)  |
///      | other EVM | `id`     | `0x80000000 + id`                   |
///
library ENSIP19 {
    /// @dev Extract chain ID from coin type.
    ///      * `chainFromCoinType(60) = 1`
    ///      * `chainFromCoinType(0x80002105) = 8453`
    ///      * `chainFromCoinType(COIN_TYPE_DEFAULT) = 0`
    ///      * `chainFromCoinType(0) = 0` (Bitcoin)
    /// @param coinType The coin type.
    /// @return The chain ID or 0 if default or non-EVM chain.
    function chainFromCoinType(uint256 coinType) internal pure returns (uint32) {
        if (coinType == COIN_TYPE_ETH) return CHAIN_ID_ETH;
        coinType ^= COIN_TYPE_DEFAULT;
        return uint32(coinType < COIN_TYPE_DEFAULT ? coinType : 0);
    }

    /// @dev Derive coin type from chain ID.
    ///      Assumes `chainId < 2**31`: larger chain IDs have no EVM coin type, and the result for them
    ///      is not one (`isEVMCoinType()` is false).
    ///      Check the range before narrowing `block.chainid` to `uint32`.
    ///      * `coinTypeFromChain(1) = 60`
    ///      * `coinTypeFromChain(8453) = 0x80002105`
    ///      * `coinTypeFromChain(0) = COIN_TYPE_DEFAULT`
    /// @param chainId The chain ID.
    /// @return The coin type.
    function coinTypeFromChain(uint32 chainId) internal pure returns (uint256) {
        return chainId == CHAIN_ID_ETH ? COIN_TYPE_ETH : COIN_TYPE_DEFAULT + chainId;
    }

    /// @dev Determine if coin type is for an EVM address.
    /// @param coinType The coin type.
    /// @return True if coin type represents an EVM address.
    function isEVMCoinType(uint256 coinType) internal pure returns (bool) {
        return coinType == COIN_TYPE_DEFAULT || chainFromCoinType(coinType) > 0;
    }
}
