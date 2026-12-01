// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";

import {NameCoder} from "../src/NameCoder.sol";

/// @dev External wrapper so reverts can be caught with `vm.expectRevert`.
contract NameCoderHarness {
    function encode(string memory ens) external pure returns (bytes memory) {
        return NameCoder.encode(ens);
    }

    function decode(bytes memory dns) external pure returns (string memory) {
        return NameCoder.decode(dns);
    }

    function labelOffsets(bytes memory name, uint256 offset) external pure returns (uint256[] memory) {
        return NameCoder.labelOffsets(name, offset);
    }

    function namehash(bytes memory name, uint256 offset) external pure returns (bytes32) {
        return NameCoder.namehash(name, offset);
    }

    function countLabels(bytes memory name, uint256 offset) external pure returns (uint256) {
        return NameCoder.countLabels(name, offset);
    }

    function nextLabel(bytes memory name, uint256 offset) external pure returns (uint8, uint256) {
        return NameCoder.nextLabel(name, offset);
    }

    function firstLabel(bytes memory name) external pure returns (string memory) {
        return NameCoder.firstLabel(name);
    }

    function addLabel(bytes memory name, string memory label) external pure returns (bytes memory) {
        return NameCoder.addLabel(name, label);
    }

    function matchSuffix(bytes memory name, uint256 offset, bytes32 nodeSuffix)
        external
        pure
        returns (bool, bytes32, uint256, uint256)
    {
        return NameCoder.matchSuffix(name, offset, nodeSuffix);
    }
}

contract NameCoderTest is Test {
    NameCoderHarness h = new NameCoderHarness();

    function _namehash(string memory ens) internal pure returns (bytes32 node) {
        // reference implementation: split on "." from the right
        bytes memory v = bytes(ens);
        uint256 end = v.length;
        if (end == 0) return bytes32(0);
        for (uint256 i = end; i > 0; i--) {
            if (v[i - 1] == ".") {
                node = keccak256(abi.encode(node, keccak256(_slice(v, i, end))));
                end = i - 1;
            }
        }
        node = keccak256(abi.encode(node, keccak256(_slice(v, 0, end))));
    }

    function _slice(bytes memory v, uint256 a, uint256 b) internal pure returns (bytes memory r) {
        r = new bytes(b - a);
        for (uint256 i; i < r.length; i++) {
            r[i] = v[a + i];
        }
    }

    ////////////////////////////////////////////////////////////////////////
    // encode / decode
    ////////////////////////////////////////////////////////////////////////

    function test_encode() external view {
        assertEq(h.encode(""), hex"00");
        assertEq(h.encode("eth"), "\x03eth\x00");
        assertEq(h.encode("aaa.bb.c"), "\x03aaa\x02bb\x01c\x00");
    }

    function test_decode() external view {
        assertEq(h.decode(hex"00"), "");
        assertEq(h.decode("\x03eth\x00"), "eth");
        assertEq(h.decode("\x03aaa\x02bb\x01c\x00"), "aaa.bb.c");
    }

    function test_encode_longLabel() external view {
        string memory label = string(new bytes(255));
        assertEq(h.encode(label).length, 257);
    }

    function test_encode_revert_emptyLabel() external {
        vm.expectRevert(abi.encodeWithSelector(NameCoder.DNSEncodingFailed.selector, "a..b"));
        h.encode("a..b");
        vm.expectRevert(abi.encodeWithSelector(NameCoder.DNSEncodingFailed.selector, "."));
        h.encode(".");
        vm.expectRevert(abi.encodeWithSelector(NameCoder.DNSEncodingFailed.selector, "a."));
        h.encode("a.");
    }

    function test_encode_revert_labelTooLong() external {
        string memory label = string(new bytes(256));
        vm.expectRevert(abi.encodeWithSelector(NameCoder.DNSEncodingFailed.selector, label));
        h.encode(label);
    }

    function test_decode_revert_malformed() external {
        bytes[5] memory bad = [bytes(""), hex"01", "\x03eth", "\x03eth\x00\x00", "\x04eth\x00"];
        for (uint256 i; i < bad.length; i++) {
            vm.expectRevert(abi.encodeWithSelector(NameCoder.DNSDecodingFailed.selector, bad[i]));
            h.decode(bad[i]);
        }
    }

    function test_decode_revert_stopInLabel() external {
        bytes memory dns = "\x03a.b\x00";
        vm.expectRevert(abi.encodeWithSelector(NameCoder.DNSDecodingFailed.selector, dns));
        h.decode(dns);
    }

    /// @dev Exercise the word-wise "." scan across 32-byte boundaries.
    function test_decode_stopScan_boundaries() external view {
        for (uint256 n = 1; n < 80; n++) {
            for (uint256 pos; pos <= n; pos++) {
                bytes memory label = new bytes(n);
                for (uint256 i; i < n; i++) {
                    label[i] = "a";
                }
                if (pos < n) label[pos] = ".";
                bytes memory dns = abi.encodePacked(uint8(n), label, "\x03eth\x00");
                try h.decode(dns) returns (string memory ens) {
                    assertEq(pos, n, "accepted stop");
                    assertEq(ens, string(abi.encodePacked(label, ".eth")));
                } catch {
                    assertLt(pos, n, "rejected clean label");
                }
            }
        }
    }

    function testFuzz_roundtrip(uint8 a, uint8 b, uint8 c) external view {
        vm.assume(a > 0 && b > 0 && c > 0);
        string memory ens = string(abi.encodePacked(_label(a, "x"), ".", _label(b, "y"), ".", _label(c, "z")));
        bytes memory dns = h.encode(ens);
        assertEq(dns.length, bytes(ens).length + 2);
        assertEq(h.decode(dns), ens);
        assertEq(h.namehash(dns, 0), _namehash(ens));
        assertEq(h.countLabels(dns, 0), 3);
    }

    function _label(uint256 n, bytes1 ch) internal pure returns (bytes memory v) {
        v = new bytes(n);
        for (uint256 i; i < n; i++) {
            v[i] = ch;
        }
    }

    ////////////////////////////////////////////////////////////////////////
    // labels & hashing
    ////////////////////////////////////////////////////////////////////////

    function test_namehash() external view {
        assertEq(h.namehash(hex"00", 0), bytes32(0));
        assertEq(h.namehash("\x03eth\x00", 0), NameCoder.ETH_NODE);
        assertEq(
            h.namehash("\x03foo\x03eth\x00", 0), 0xde9b09fd7c5f901e23a3f19fecc54828e9c848539801e86591bd9801b019f84f
        );
        assertEq(h.namehash("\x03foo\x03eth\x00", 4), NameCoder.ETH_NODE);
    }

    function test_labelOffsets() external pure {
        uint256[] memory v = NameCoder.labelOffsets("\x01a\x02bb\x03eth\x00", 0);
        assertEq(v.length, 3);
        assertEq(v[0], 0);
        assertEq(v[1], 2);
        assertEq(v[2], 5);
        v = NameCoder.labelOffsets("\x01a\x02bb\x03eth\x00", 5);
        assertEq(v.length, 1);
        assertEq(v[0], 5);
        assertEq(NameCoder.labelOffsets(hex"00", 0).length, 0);
    }

    /// @dev The array is built in place, so the free memory pointer must end up past it.
    function test_labelOffsets_allocation() external pure {
        uint256[] memory v = NameCoder.labelOffsets("\x01a\x02bb\x03eth\x00", 0);
        bytes memory after_ = new bytes(32);
        after_[0] = 0xff;
        assertEq(v.length, 3);
        assertEq(v[0], 0);
        assertEq(v[2], 5);
        uint256 a;
        uint256 b;
        assembly {
            a := v
            b := after_
        }
        assertEq(b, a + 32 * 4);
    }

    function test_labelOffsets_revert() external {
        vm.expectRevert(abi.encodeWithSelector(NameCoder.DNSDecodingFailed.selector, bytes("\x01a\x05bb\x00")));
        h.labelOffsets("\x01a\x05bb\x00", 0);
    }

    function test_deepName() external pure {
        bytes memory name = hex"00";
        bytes32 node;
        for (uint256 i; i < 1000; i++) {
            name = abi.encodePacked(hex"0161", name);
            node = NameCoder.childhash(node, keccak256("a"));
        }
        assertEq(NameCoder.namehash(name, 0), node);
        assertEq(NameCoder.labelOffsets(name, 0).length, 1000);
    }

    /// @dev Reference: validate with `nextLabel()` and collect offsets.
    function refOffsets(bytes memory name, uint256 offset) external pure returns (uint256[] memory v) {
        v = new uint256[](name.length);
        uint256 n;
        while (true) {
            (uint8 size, uint256 next) = NameCoder.nextLabel(name, offset);
            if (size == 0) break;
            v[n++] = offset;
            offset = next;
        }
        assembly {
            mstore(v, n)
        }
    }

    /// @dev `labelOffsets()` / `countLabels()` must accept/reject exactly like `nextLabel()`.
    function testFuzz_labelOffsets_matchesNextLabel(bytes memory name, uint8 offset) external view {
        (bool okRef, bytes memory retRef) = address(this).staticcall(abi.encodeCall(this.refOffsets, (name, offset)));
        (bool ok, bytes memory ret) = address(h).staticcall(abi.encodeCall(h.labelOffsets, (name, offset)));
        assertEq(ok, okRef, "ok");
        assertEq(ret, retRef, "ret");
        if (ok) {
            uint256[] memory v = abi.decode(ret, (uint256[]));
            assertEq(NameCoder.countLabels(name, offset), v.length, "count");
        }
    }

    /// @dev Reference: byte-by-byte decode.
    function refDecode(bytes memory dns) external view returns (string memory) {
        uint256[] memory v = this.refOffsets(dns, 0);
        bytes memory out;
        for (uint256 i; i < v.length; i++) {
            uint256 size = uint8(dns[v[i]]);
            for (uint256 j = 1; j <= size; j++) {
                require(dns[v[i] + j] != ".", "stop");
            }
            out = abi.encodePacked(out, i > 0 ? "." : "", _slice(dns, v[i] + 1, v[i] + 1 + size));
        }
        return string(out);
    }

    function testFuzz_decode_matchesReference(bytes memory dns) external view {
        (bool okRef, bytes memory retRef) = address(this).staticcall(abi.encodeCall(this.refDecode, (dns)));
        (bool ok, bytes memory ret) = address(h).staticcall(abi.encodeCall(h.decode, (dns)));
        assertEq(ok, okRef, "ok");
        if (ok) assertEq(ret, retRef, "ret");
    }

    function testFuzz_decode_structured(uint8[6] memory sizes, uint8 n, uint256 dotAt) external view {
        n %= 7;
        bytes memory dns = hex"00";
        for (uint256 i; i < n; i++) {
            uint256 size = 1 + (sizes[i] % 64);
            bytes memory label = new bytes(size);
            for (uint256 j; j < size; j++) {
                label[j] = "x";
            }
            dns = abi.encodePacked(uint8(size), label, dns);
        }
        if (dotAt % 3 == 0 && dns.length > 1) {
            uint256 k = dotAt % (dns.length - 1);
            if (dns[k] == "x") dns[k] = "."; // only corrupt label bytes, never lengths
        }
        (bool okRef, bytes memory retRef) = address(this).staticcall(abi.encodeCall(this.refDecode, (dns)));
        (bool ok, bytes memory ret) = address(h).staticcall(abi.encodeCall(h.decode, (dns)));
        assertEq(ok, okRef, "ok");
        if (ok) assertEq(ret, retRef, "ret");
    }

    /// @dev A label of length 46 has a "." (0x2e) length byte, which must not be mistaken for a stop.
    function test_decode_length46() external view {
        string memory label = string(_label(46, "x"));
        string memory ens = string(abi.encodePacked("a.", label, ".", label));
        bytes memory dns = h.encode(ens);
        assertEq(dns[2], bytes1(0x2e));
        assertEq(h.decode(dns), ens);
    }

    /// @dev Valid names: bias fuzz towards well-formed encodings.
    function testFuzz_labelOffsets_valid(uint8[6] memory sizes, uint8 n) external pure {
        n %= 7;
        bytes memory name = hex"00";
        for (uint256 i; i < n; i++) {
            uint256 size = 1 + (sizes[i] % 64);
            name = abi.encodePacked(uint8(size), new bytes(size), name);
        }
        uint256[] memory v = NameCoder.labelOffsets(name, 0);
        assertEq(v.length, n);
        for (uint256 i; i < v.length; i++) {
            (uint8 size,) = NameCoder.nextLabel(name, v[i]);
            bytes memory expected = _slice(name, v[i] + 1, v[i] + 1 + size);
            assertEq(NameCoder.labelhashAt(name, v[i]), keccak256(expected), "labelhashAt");
            assertEq(bytes(NameCoder.labelAt(name, v[i])), expected, "labelAt");
        }
    }

    function test_labelAt() external pure {
        bytes memory name = "\x03abc\x02de\x00";
        assertEq(NameCoder.labelAt(name, 0), "abc");
        assertEq(NameCoder.labelAt(name, 4), "de");
        assertEq(NameCoder.labelhashAt(name, 4), keccak256("de"));
        // allocation is respected
        string memory a = NameCoder.labelAt(name, 0);
        bytes memory b = new bytes(1);
        b[0] = 0xff;
        assertEq(a, "abc");
    }

    /// @dev Reference: ensdomains/ens-contracts `StringUtils.strlen()` (verbatim logic).
    function refStrlen(string memory s) public pure returns (uint256) {
        uint256 len;
        uint256 i = 0;
        uint256 bytelength = bytes(s).length;
        for (len = 0; i < bytelength; len++) {
            bytes1 b = bytes(s)[i];
            if (b < 0x80) {
                i += 1;
            } else if (b < 0xE0) {
                i += 2;
            } else if (b < 0xF0) {
                i += 3;
            } else if (b < 0xF8) {
                i += 4;
            } else if (b < 0xFC) {
                i += 5;
            } else {
                i += 6;
            }
        }
        return len;
    }

    function test_countCodepoints() external pure {
        assertEq(NameCoder.countCodepoints(""), 0);
        assertEq(NameCoder.countCodepoints("abc"), 3);
        assertEq(NameCoder.countCodepoints(unicode"é"), 1); // 2 bytes
        assertEq(NameCoder.countCodepoints(unicode"€"), 1); // 3 bytes
        assertEq(NameCoder.countCodepoints(unicode"😀"), 1); // 4 bytes
        assertEq(NameCoder.countCodepoints(unicode"👨‍👩‍👧"), 5); // ZWJ sequence
        assertEq(NameCoder.countCodepoints(unicode"ab😀c"), 4);
        assertEq(NameCoder.countCodepoints(string(bytes(hex"80808080"))), 2); // invalid: matches strlen
        assertEq(NameCoder.countCodepoints(string(bytes(hex"61f0"))), 2); // truncated final sequence
    }

    /// @dev Must equal upstream `strlen()` for any bytes, valid UTF-8 or not.
    function testFuzz_countCodepoints_matchesStrlen(bytes memory v) external pure {
        assertEq(NameCoder.countCodepoints(string(v)), refStrlen(string(v)));
    }

    /// @dev Bias towards lead bytes near the thresholds.
    function testFuzz_countCodepoints_thresholds(uint8[16] memory bs) external pure {
        bytes memory v = new bytes(16);
        uint8[10] memory edges = [0x7f, 0x80, 0xdf, 0xe0, 0xef, 0xf0, 0xf7, 0xf8, 0xfb, 0xfc];
        for (uint256 i; i < 16; i++) {
            v[i] = bytes1(bs[i] % 2 == 0 ? edges[bs[i] % 10] : bs[i]);
        }
        assertEq(NameCoder.countCodepoints(string(v)), refStrlen(string(v)));
    }

    function test_labelhash() external pure {
        assertEq(NameCoder.labelhash("eth"), keccak256("eth"));
        assertEq(NameCoder.labelhash(""), keccak256(""));
    }

    function test_childhash() external pure {
        assertEq(NameCoder.childhash(bytes32(0), NameCoder.labelhash("eth")), NameCoder.ETH_NODE);
        assertEq(
            NameCoder.childhash(NameCoder.ETH_NODE, NameCoder.labelhash("foo")),
            0xde9b09fd7c5f901e23a3f19fecc54828e9c848539801e86591bd9801b019f84f
        );
    }

    function test_nextLabel() external {
        (uint8 size, uint256 next) = h.nextLabel("\x03abc\x00", 0);
        assertEq(size, 3);
        assertEq(next, 4);
        (size, next) = h.nextLabel("\x03abc\x00", 4);
        assertEq(size, 0);
        assertEq(next, 5);
        vm.expectRevert(abi.encodeWithSelector(NameCoder.DNSDecodingFailed.selector, bytes("\x03abc\x00")));
        h.nextLabel("\x03abc\x00", 5);
    }

    function test_firstLabel() external {
        assertEq(h.firstLabel("\x03abc\x03eth\x00"), "abc");
        vm.expectRevert(NameCoder.LabelIsEmpty.selector);
        h.firstLabel(hex"00");
    }

    function test_addLabel() external {
        assertEq(h.addLabel("\x03eth\x00", "test"), "\x04test\x03eth\x00");
        assertEq(h.addLabel(hex"00", "eth"), "\x03eth\x00");
        assertEq(NameCoder.ethName("test"), "\x04test\x03eth\x00");
        vm.expectRevert(NameCoder.LabelIsEmpty.selector);
        h.addLabel(hex"00", "");
        string memory long = string(new bytes(256));
        vm.expectRevert(abi.encodeWithSelector(NameCoder.LabelIsTooLong.selector, long));
        h.addLabel(hex"00", long);
    }

    function test_matchSuffix() external view {
        bytes memory name = "\x01a\x03foo\x03eth\x00";
        (bool matched, bytes32 node, uint256 prevOffset, uint256 matchOffset) =
            h.matchSuffix(name, 0, NameCoder.ETH_NODE);
        assertTrue(matched);
        assertEq(node, h.namehash(name, 0));
        assertEq(prevOffset, 2); // "foo"
        assertEq(matchOffset, 6); // "eth"

        (matched,,,) = h.matchSuffix(name, 0, keccak256("nope"));
        assertFalse(matched);
    }
}
