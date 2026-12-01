// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test, console} from "forge-std/Test.sol";

import {NameCoder} from "../../src/NameCoder.sol";
import {LibResolution} from "../../src/LibResolution.sol";
import {IRegistry} from "../../src/IRegistry.sol";
import {LibResolutionRecursive, NameCoderRecursive} from "../reference/LibResolutionRecursive.sol";

contract ChainRegistry {
    // every label resolves to itself as subregistry; resolver set on every label
    function getSubregistry(string calldata) external view returns (IRegistry) {
        return IRegistry(address(this));
    }

    function getResolver(string calldata) external pure returns (address) {
        return address(1);
    }

    function getParent() external pure returns (IRegistry, string memory) {}
}

contract BenchHarness {
    function namehash(bytes memory name) external pure returns (bytes32) {
        return NameCoder.namehash(name, 0);
    }

    function findResolver(IRegistry root, bytes memory name) external view returns (address r) {
        (, r,,) = LibResolution.findResolver(root, name, 0);
    }

    function encode(string memory ens) external pure returns (bytes memory) {
        return NameCoder.encode(ens);
    }

    function decode(bytes memory dns) external pure returns (string memory) {
        return NameCoder.decode(dns);
    }

    function namehashRecursive(bytes memory name) external pure returns (bytes32) {
        return NameCoderRecursive.namehash(name, 0);
    }

    function findResolverRecursive(IRegistry root, bytes memory name) external view returns (address r) {
        (, r,,) = LibResolutionRecursive.findResolver(root, name, 0);
    }
}

/// @dev Run with `forge test --mc BenchTest -vv` to print gas usage.
contract BenchTest is Test {
    BenchHarness h = new BenchHarness();
    IRegistry chain = IRegistry(address(new ChainRegistry()));

    /// @dev `labels` copies of "abc", built in one allocation.
    function _name(uint256 labels) internal pure returns (bytes memory name) {
        name = new bytes(labels * 4 + 1);
        for (uint256 i; i < labels; i++) {
            name[i * 4] = 0x03;
            name[i * 4 + 1] = "a";
            name[i * 4 + 2] = "b";
            name[i * 4 + 3] = "c";
        }
    }

    function test_bench_namehash() external view {
        uint256[5] memory sizes = [uint256(1), 2, 5, 20, 100];
        for (uint256 i; i < sizes.length; i++) {
            bytes memory name = _name(sizes[i]);
            uint256 g = gasleft();
            h.namehash(name);
            g -= gasleft();
            uint256 g0 = gasleft();
            h.namehashRecursive(name);
            g0 -= gasleft();
            console.log("namehash labels=%s iterative=%s recursive=%s", sizes[i], g, g0);
        }
    }

    function test_bench_findResolver() external view {
        uint256[4] memory sizes = [uint256(1), 2, 5, 20];
        for (uint256 i; i < sizes.length; i++) {
            bytes memory name = _name(sizes[i]);
            uint256 g = gasleft();
            h.findResolver(chain, name);
            g -= gasleft();
            uint256 g0 = gasleft();
            h.findResolverRecursive(chain, name);
            g0 -= gasleft();
            console.log("findResolver labels=%s iterative=%s recursive=%s", sizes[i], g, g0);
        }
    }

    function test_bench_encodeDecode() external view {
        string[3] memory names =
            ["vitalik.eth", "abcdefghijklmnopqrst.abcdefghijklmnopqrst.eth", "a.b.c.d.e.f.g.h.i.j.eth"];
        for (uint256 i; i < names.length; i++) {
            bytes memory dns = h.encode(names[i]);
            uint256 g = gasleft();
            h.encode(names[i]);
            g -= gasleft();
            uint256 g2 = gasleft();
            h.decode(dns);
            g2 -= gasleft();
            console.log("%s encode=%s decode=%s", names[i], g, g2);
        }
    }

    function test_bench_maxDepth() external view {
        uint256 ok;
        for (uint256 n = 250; n <= 5000; n += 250) {
            try h.namehash{gas: 30_000_000}(_name(n)) {
                ok = n;
            } catch {
                break;
            }
        }
        console.log("namehash max labels (step 250, <=5000): %s", ok);
        ok = 0;
        for (uint256 n = 50; n <= 1000; n += 50) {
            try h.findResolver{gas: 30_000_000}(chain, _name(n)) {
                ok = n;
            } catch {
                break;
            }
        }
        console.log("findResolver max labels (step 50, <=1000): %s", ok);
    }
}
