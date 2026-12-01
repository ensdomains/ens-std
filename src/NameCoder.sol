// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @dev Library for encoding/decoding names.
///      Standalone port of ensdomains/ens-contracts#staging `contracts/utils/NameCoder.sol`
///      with `LibMem` and `BytesUtils.includes()` inlined. Requires `mcopy` (Cancun).
///
/// An ENS name is stop-separated labels, eg. "aaa.bb.c".
///
/// A DNS-encoded name is composed of byte length-prefixed labels with a terminator byte.
/// eg. "\x03aaa\x02bb\x01c\x00".
///
/// * maximum label length is 255 bytes.
/// * length = 0 is reserved for the terminator (root).
/// * `dns.length == 2 + ens.length` and the mapping is injective.
///
library NameCoder {
    /// @dev The namehash of "eth".
    bytes32 internal constant ETH_NODE = 0x93cdeb708b7545dc668eb9280176169d1c33cfd8ed6f04690a0bcc88a93fc4ae;

    /// @dev The label was empty.
    ///      Error selector: `0xbf9a2740`
    error LabelIsEmpty();

    /// @dev The label was more than 255 bytes.
    ///      Error selector: `0xdab6c73c`
    error LabelIsTooLong(string label);

    /// @dev The DNS-encoded name is malformed.
    ///      Error selector: `0xba4adc23`
    error DNSDecodingFailed(bytes dns);

    /// @dev A label of the ENS name has an invalid size.
    ///      Error selector: `0x9a4c3e3b`
    error DNSEncodingFailed(string ens);

    /// @dev Read the `size` of the label at `offset`.
    ///      If `size = 0`, it must be the end of `name` (no junk at end).
    ///      Reverts `DNSDecodingFailed`.
    ///
    /// @param name The DNS-encoded name.
    /// @param offset The offset into `name` to start reading.
    ///
    /// @return size The size of the label in bytes.
    /// @return nextOffset The offset into `name` of the next label.
    function nextLabel(bytes memory name, uint256 offset) internal pure returns (uint8 size, uint256 nextOffset) {
        unchecked {
            if (offset >= name.length) {
                revert DNSDecodingFailed(name);
            }
            size = uint8(name[offset]);
            nextOffset = offset + 1 + size;
            if (size > 0 ? nextOffset >= name.length : nextOffset != name.length) {
                revert DNSDecodingFailed(name);
            }
        }
    }

    /// @dev Validate `name[offset:]` and return the offset of each label, leaf-first.
    ///      The terminator is not included: it is always at `name.length - 1`.
    ///      Iterate in reverse to walk from the root towards the leaf without recursion:
    ///
    ///          uint256[] memory v = NameCoder.labelOffsets(name, 0);
    ///          for (uint256 i = v.length; i > 0; ) {
    ///              uint256 off = v[--i]; // tld first, leaf last
    ///              ...
    ///          }
    ///
    ///      * `labelOffsets("\x01a\x02bb\x03eth\x00", 0) = [0, 2, 5]`
    ///      * `labelOffsets("\x00", 0) = []`
    ///      Reverts like `nextLabel()`.
    ///
    /// @param name The DNS-encoded name.
    /// @param offset The offset into `name` to start reading.
    ///
    /// @return offsets The offset of each label in `name[offset:]`.
    function labelOffsets(bytes memory name, uint256 offset) internal pure returns (uint256[] memory offsets) {
        uint256 ptr;
        assembly {
            offsets := mload(0x40) // build in place: `_scan()` only allocates when reverting
            ptr := offsets
        }
        uint256 n = _scan(name, offset, ptr);
        assembly {
            mstore(offsets, n)
            mstore(0x40, add(offsets, shl(5, add(n, 1)))) // allocate
        }
    }

    /// @dev Read the label at `offset` without validation.
    ///      Assumes `offset` came from `labelOffsets()` (or was validated by `nextLabel()`).
    ///      Memory-safe for any input, but returns garbage for an invalid `offset`.
    ///
    /// @param name The DNS-encoded name.
    /// @param offset The offset of a label in `name`.
    ///
    /// @return label The label at `offset`.
    function labelAt(bytes memory name, uint256 offset) internal pure returns (string memory label) {
        assembly {
            let p := add(add(name, 32), offset)
            let size := byte(0, mload(p))
            label := mload(0x40)
            mstore(label, size)
            mcopy(add(label, 32), add(p, 1), size)
            mstore(0x40, add(add(label, 32), and(add(size, 31), not(31)))) // allocate
        }
    }

    /// @dev Compute the labelhash of the label at `offset` without validation.
    ///      Assumes `offset` came from `labelOffsets()` (or was validated by `nextLabel()`).
    ///      Memory-safe for any input, but returns garbage for an invalid `offset`.
    ///      Note: the terminator hashes to `keccak256("")`, not `0`.
    ///
    /// @param name The DNS-encoded name.
    /// @param offset The offset of a label in `name`.
    ///
    /// @return labelHash The labelhash of the label at `offset`.
    function labelhashAt(bytes memory name, uint256 offset) internal pure returns (bytes32 labelHash) {
        assembly {
            let p := add(add(name, 32), offset)
            labelHash := keccak256(add(p, 1), byte(0, mload(p)))
        }
    }

    /// @dev Find the offset of the label before `offset` in `name`.
    ///      * `prevOffset(name, 0)` reverts
    ///      * `prevOffset(name, name.length + 1)` reverts
    ///      * `prevOffset(name, name.length) = name.length - 1`
    ///      * `prevOffset(name, name.length - 1) = <tld>`
    ///      Reverts `DNSDecodingFailed`.
    ///
    /// @param name The DNS-encoded name.
    /// @param offset The offset into `name` to start reading backwards.
    ///
    /// @return prevOffset The offset into `name` of the previous label.
    function prevLabel(bytes memory name, uint256 offset) internal pure returns (uint256 prevOffset) {
        while (true) {
            (, uint256 nextOffset) = nextLabel(name, prevOffset);
            if (nextOffset == offset) break;
            if (nextOffset > offset) {
                revert DNSDecodingFailed(name);
            }
            prevOffset = nextOffset;
        }
    }

    /// @dev Count number of labels in `name`.
    ///      * `countLabels("\x03eth\x00") = 1`
    ///      * `countLabels("\x00") = 0`
    ///      Reverts like `nextLabel()`.
    ///
    /// @param name The DNS-encoded parent name.
    /// @param offset The offset into `name` to start hashing.
    ///
    /// @return count The number of labels.
    function countLabels(bytes memory name, uint256 offset) internal pure returns (uint256 count) {
        return _scan(name, offset, 0);
    }

    /// @dev Compute the ENS labelhash of the label at `offset` and the offset for the next label.
    ///      Reverts `DNSDecodingFailed`.
    ///
    /// @param name The DNS-encoded name.
    /// @param offset The offset into `name` to start reading.
    ///
    /// @return labelHash The resulting labelhash.
    /// @return nextOffset The offset into `name` of the next label.
    function readLabelHash(bytes memory name, uint256 offset)
        internal
        pure
        returns (bytes32 labelHash, uint256 nextOffset)
    {
        uint8 size;
        (size, nextOffset) = nextLabel(name, offset);
        if (size > 0) {
            labelHash = labelhashAt(name, offset);
        }
    }

    /// @dev Read label at offset from a DNS-encoded name and the offset for the next label.
    ///      * `extractLabel("\x03abc\x00", 0) = ("abc", 4)`
    ///      * `extractLabel("\x00", 0) = ("", 1)`
    ///      Reverts `DNSDecodingFailed`.
    ///
    /// @param name The DNS-encoded name.
    /// @param offset The offset into `name` to start reading.
    ///
    /// @return label The label corresponding to `offset`.
    /// @return nextOffset The offset into `name` of the next label.
    function extractLabel(bytes memory name, uint256 offset)
        internal
        pure
        returns (string memory label, uint256 nextOffset)
    {
        uint8 size;
        (size, nextOffset) = nextLabel(name, offset);
        bytes memory v = new bytes(size);
        assembly {
            mcopy(add(v, 32), add(add(name, offset), 33), size)
        }
        label = string(v);
    }

    /// @dev Reads first label from a DNS-encoded name.
    ///      Reverts `DNSDecodingFailed`.
    ///      Reverts `LabelIsEmpty` if the label was empty.
    ///
    /// @param name The DNS-encoded name.
    ///
    /// @return The first label.
    function firstLabel(bytes memory name) internal pure returns (string memory) {
        (string memory label,) = extractLabel(name, 0);
        if (bytes(label).length == 0) {
            revert LabelIsEmpty();
        }
        return label;
    }

    /// @dev Compute the namehash of `name[offset:]`.
    ///      Reverts `DNSDecodingFailed`.
    ///
    /// @param name The DNS-encoded name.
    /// @param offset The offset into `name` to start hashing.
    ///
    /// @return hash The namehash of `name[offset:]`.
    function namehash(bytes memory name, uint256 offset) internal pure returns (bytes32 hash) {
        uint256[] memory v = labelOffsets(name, offset);
        for (uint256 i = v.length; i > 0;) {
            unchecked {
                --i;
            }
            hash = childhash(hash, labelhashAt(name, v[i]));
        }
    }

    /// @dev Compute the labelhash of `label`.
    ///      * `labelhash("eth") = keccak256("eth")`
    ///      * `uint256(labelhash(label))` is the ENSv2 label ID (see `LibRegistry.withVersion()`).
    ///
    /// @param label The label to hash.
    ///
    /// @return The labelhash.
    function labelhash(string memory label) internal pure returns (bytes32) {
        return keccak256(bytes(label));
    }

    /// @dev Compute a child namehash from a parent namehash and child labelhash.
    ///
    /// @param parentNode The namehash of the parent.
    /// @param labelHash The labelhash of the child.
    ///
    /// @return node The namehash of the child.
    function childhash(bytes32 parentNode, bytes32 labelHash) internal pure returns (bytes32 node) {
        // ~100 gas less than: keccak256(abi.encode(parentNode, labelHash))
        assembly {
            mstore(0, parentNode)
            mstore(32, labelHash)
            node := keccak256(0, 64)
        }
    }

    /// @dev Convert DNS-encoded name to ENS name.
    ///      * `decode("\x00") = ""`
    ///      * `decode("\x03eth\x00") = "eth"`
    ///      * `decode("\x03aaa\x02bb\x01c\x00") = "aa.bb.c"`
    ///      * `decode("\x03a.b\x00")` reverts
    ///      Reverts like `nextLabel()`.
    ///
    /// @param dns The DNS-encoded name to convert.
    ///
    /// @return ens The equivalent ENS name.
    function decode(bytes memory dns) internal pure returns (string memory ens) {
        unchecked {
            uint256 n = dns.length;
            if (n == 1 && dns[0] == 0) return ""; // only valid answer is root
            if (n < 3) revert DNSDecodingFailed(dns);
            bytes memory v = new bytes(n - 2); // always 2-shorter
            assembly {
                mcopy(add(v, 32), add(dns, 33), sub(n, 2)) // shift by -1 byte
            }
            uint256 offset;
            while (true) {
                (uint8 size, uint256 nextOffset) = nextLabel(dns, offset);
                if (size == 0) break;
                if (_includesStop(v, offset, size)) {
                    revert DNSDecodingFailed(dns); // malicious label
                }
                if (offset > 0) {
                    v[offset - 1] = ".";
                }
                offset = nextOffset;
            }
            return string(v);
        }
    }

    /// @dev Convert ENS name to DNS-encoded name.
    ///      * `encode("aaa.bb.c") = "\x03aaa\x02bb\x01c\x00"`
    ///      * `encode("eth") = "\x03eth\x00"`
    ///      * `encode("") = "\x00"`
    ///      Reverts `DNSEncodingFailed`.
    ///
    /// @param ens The ENS name to convert.
    ///
    /// @return dns The corresponding DNS-encoded name, eg. `\x03aaa\x02bb\x01c\x00`.
    function encode(string memory ens) internal pure returns (bytes memory dns) {
        unchecked {
            uint256 n = bytes(ens).length;
            if (n == 0) return hex"00"; // root
            dns = new bytes(n + 2); // always 2-longer
            assembly {
                mcopy(add(dns, 33), add(ens, 32), n) // shift by +1 byte
            }
            uint256 start; // remember position to write length
            uint256 size;
            for (uint256 i; i < n; ++i) {
                if (bytes(ens)[i] == ".") {
                    size = i - start;
                    if (size == 0 || size > 255) {
                        revert DNSEncodingFailed(ens);
                    }
                    dns[start] = bytes1(uint8(size));
                    start = i + 1;
                }
            }
            size = n - start;
            if (size == 0 || size > 255) {
                revert DNSEncodingFailed(ens);
            }
            dns[start] = bytes1(uint8(size));
        }
    }

    /// @dev Find the offset into `name` that namehashes to `nodeSuffix`.
    ///      Reverts `DNSDecodingFailed`.
    ///
    /// @param name The DNS-encoded name to search.
    /// @param offset The offset into `name` to start searching.
    /// @param nodeSuffix The namehash to match.
    ///
    /// @return matched True if `name` ends with `nodeSuffix`.
    /// @return node The namehash of `name[offset:]`.
    /// @return prevOffset The offset into `name` of the label before `nodeSuffix`, or `matchOffset` if no match or no prior label.
    /// @return matchOffset The offset into `name` that namehashes to the `nodeSuffix`, or 0 if no match.
    function matchSuffix(bytes memory name, uint256 offset, bytes32 nodeSuffix)
        internal
        pure
        returns (bool matched, bytes32 node, uint256 prevOffset, uint256 matchOffset)
    {
        uint256[] memory v = labelOffsets(name, offset);
        uint256 cur = name.length - 1; // terminator: node = namehash(name[cur:])
        for (uint256 i = v.length; i > 0;) {
            unchecked {
                --i;
            }
            uint256 off = v[i];
            if (node == nodeSuffix) {
                matched = true;
                prevOffset = off;
                matchOffset = cur;
            }
            node = childhash(node, labelhashAt(name, off));
            cur = off;
        }
        if (node == nodeSuffix) {
            matched = true;
            prevOffset = matchOffset = cur;
        }
    }

    /// @dev Assert `label` is an encodable size.
    ///
    /// @param label The label to check.
    ///
    /// @return The size of the label.
    function assertLabelSize(string memory label) internal pure returns (uint8) {
        uint256 n = bytes(label).length;
        if (n == 0) revert LabelIsEmpty();
        if (n > 255) revert LabelIsTooLong(label);
        return uint8(n);
    }

    /// @dev Prepend `label` to DNS-encoded `name`.
    ///      * `addLabel("\x03eth\x00", "test") = "\x04test\x03eth\x00"`
    ///      * `addLabel("\x00", "eth") = "\x03eth\x00"`
    ///      * `addLabel("", "abc") = "\x03abc"` invalid
    ///      * `addLabel("", "")` reverts
    ///      Assumes `name` is properly encoded.
    ///      Reverts like `assertLabelSize()`.
    ///
    /// @param name The DNS-encoded parent name.
    /// @param label The child label to prepend.
    ///
    /// @return The DNS-encoded child name.
    function addLabel(bytes memory name, string memory label) internal pure returns (bytes memory) {
        return abi.encodePacked(assertLabelSize(label), label, name);
    }

    /// @dev Transform `label` to DNS-encoded `{label}.eth`.
    ///      * `ethName("test") = "\x04test\x03eth\x00"`
    ///      Behaves like `addLabel()`.
    ///
    /// @param label The label to encode.
    ///
    /// @return The DNS-encoded name.
    function ethName(string memory label) internal pure returns (bytes memory) {
        return addLabel("\x03eth\x00", label);
    }

    /// @dev Validate `name[offset:]` like repeated `nextLabel()` and count the labels.
    ///      If `dst != 0`, write the offset of label `i` to `dst + 32 * (i + 1)` (uninitialized memory).
    ///      Reverts `DNSDecodingFailed`.
    function _scan(bytes memory name, uint256 offset, uint256 dst) private pure returns (uint256 count) {
        bool ok;
        assembly {
            let n := mload(name)
            let p := add(name, 32)
            for {} lt(offset, n) {} {
                let size := byte(0, mload(add(p, offset)))
                if iszero(size) {
                    ok := eq(add(offset, 1), n) // terminator must be last
                    break
                }
                let next := add(add(offset, 1), size)
                if iszero(lt(next, n)) { break } // label overflows or no terminator
                count := add(count, 1)
                if dst { mstore(add(dst, shl(5, count)), offset) }
                offset := next
            }
        }
        if (!ok) revert DNSDecodingFailed(name);
    }

    /// @dev Efficiently check if `v[off:off+len]` contains a "." byte.
    ///      Assumes `off + len <= v.length`.
    function _includesStop(bytes memory v, uint256 off, uint256 len) private pure returns (bool) {
        unchecked {
            uint256 wide = 0x2e2e2e2e2e2e2e2e2e2e2e2e2e2e2e2e2e2e2e2e2e2e2e2e2e2e2e2e2e2e2e2e; // "." broadcast
            assembly {
                off := add(add(v, 32), off)
            }
            len += off;
            while (off < len) {
                uint256 word;
                assembly {
                    word := xor(mload(off), wide) // zero needle byte
                }
                off += 32;
                if (_hasZeroByte(word)) {
                    return off <= len || _hasZeroByte(word | ((1 << ((off - len) << 3)) - 1)); // recheck overflow by making it nonzero
                }
            }
            return false;
        }
    }

    /// @dev Returns `true` if word contains a zero byte.
    function _hasZeroByte(uint256 word) private pure returns (bool) {
        unchecked {
            return ((~word & (word - 0x0101010101010101010101010101010101010101010101010101010101010101))
                        & 0x8080808080808080808080808080808080808080808080808080808080808080) != 0;
        }
    }
}
