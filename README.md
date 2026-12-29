# ens-std

Dependency-free Solidity interfaces and core libraries for **ENSv1** and **ENSv2**.

Everything in `src/` imports only from `src/` — no OpenZeppelin, no `@ensdomains/*`, no remappings.
One import gives you everything:

```solidity
import {ENSV2, LibResolution, NameCoder, IRegistry, ITextResolver} from "ens-std/ENS.sol";
```

## Sources

| Upstream | Branch | Commit |
| --- | --- | --- |
| [ensdomains/contracts-v2](https://github.com/ensdomains/contracts-v2) | `post-audit-2` | `b2a640d` |
| [ensdomains/contracts-v2#421](https://github.com/ensdomains/contracts-v2/pull/421) (`ISharedResolver` only, **not merged**) | `feat/shared-resolver` | `606cba9` |
| [ensdomains/ens-contracts](https://github.com/ensdomains/ens-contracts) | `staging` | `e2287fc` |
| [OpenZeppelin/openzeppelin-contracts](https://github.com/OpenZeppelin/openzeppelin-contracts) | submodule of `contracts-v2` | `e4f7021` |

`python3 tools/check-upstream.py` verifies that every mirrored interface, error, event, and constant
matches these commits exactly (it also runs in CI). See [AGENTS.md](AGENTS.md) for the intentional differences.

## Layout

| File | Contents |
| --- | --- |
| `ENS.sol` | Umbrella: imports every file below, and declares the deployment addresses (`ENSV1`, `ENSV2_MAINNET`, `ENSV2_SEPOLIA`, `ENSV2()`, `UNIVERSAL_RESOLVER`) |
| `IResolverProfiles.sol` | Every resolver profile: v1/shared getters (`IAddrResolver`, `IAddressResolver`, `ITextResolver`, `IContentHashResolver`, `IABIResolver`, `IPubkeyResolver`, `INameResolver`, `IInterfaceResolver`, `IDataResolver`, `IDNS*`, …), `IExtendedResolver`, `ICompositeResolver`, `IVerifiableResolver`, `IMulticallable`, `ResolverFeatures`, and v2 name-based setters (`IAddressSetter`, `ITextSetter`, …) |
| `IRegistry.sol` | Every v2 registry profile: `IRegistry`, `IRegistryEvents`, `IOwnedRegistry`, `ITemporalRegistry`, `ITokenizedRegistry`, `IStandardRegistry`, `IPermissionedRegistry`, `IWrapperRegistry`, `IRegistryURIRenderer`, `IERC1155Singleton`, `RegistryRolesLib` |
| `IRecordResolver.sol` | Every v2 record resolver: `IRecordResolver`, `IPermissionedResolver`, `ISharedResolver` (draft), initializer, `PermissionedResolverLib` roles |
| `IContractNamer.sol` | For contracts that want a primary name: `IContractNamer` (who may name it) and `IContractName` (the name it claims) |
| `IEnhancedAccessControl.sol` | v2 EAC interface, `Grant`, `EACBaseRolesLib` |
| `IUniversalResolver.sol` | Every UniversalResolver interface: `IUniversalResolver`, `IUniversalResolverExtended`, `INormalizedUniversalResolver`, `INormalizedUniversalResolverExtended`, `IENSIP15` |
| `IRegistryV1.sol` | v1 registry (`IRegistryV1`, upstream `ENS`) |
| `IStandards.sol` | ABI-identical `IERC165`, `IERC1155`, `IERC1155MetadataURI`, `IERC7996` |
| `NameCoder.sol` | Standalone DNS-encoding library: `encode`/`decode`, `namehash`, `labelhash`, `childhash`, `countCodepoints`, `labelOffsets` cursor (uses `mcopy`) |
| `LibResolution.sol` | Iterative v2 registry traversal (port of upstream `LibResolution`, formerly `LibRegistry`), `withVersion` (from `LibLabel`), and v1 `findResolver(IRegistryV1, …)` |
| `EIP3668.sol` | CCIP Read: the `OffchainLookup` error and `EIP3668.decode()` |
| `ENSIP19.sol` | Coin type helpers: `chainFromCoinType`, `coinTypeFromChain`, `isEVMCoinType`, and `COIN_TYPE_ETH`, `COIN_TYPE_DEFAULT`, `CHAIN_ID_ETH` |
| `LibIntrospection.sol` | Non-reverting ERC-165 `supportsInterface` / ERC-7996 `supportsFeature` checks |

## Requirements

| Files | Solidity | EVM |
| --- | --- | --- |
| `I*.sol` (interfaces), `EIP3668.sol`, `ENSIP19.sol` | `>=0.8.4` | any |
| `LibIntrospection.sol` | `>=0.8.13` | any |
| `NameCoder.sol`, `LibResolution.sol`, `ENS.sol` | `>=0.8.24` | `cancun`+ (`mcopy`) |

Import individual files to use the interfaces with an older compiler.

## Usage

```bash
forge install ensdomains/ens-std
```

Foundry auto-remaps `ens-std/` to `lib/ens-std/src/`, so no `remappings.txt` is needed:

```solidity
import {LibResolution, NameCoder, IRegistry} from "ens-std/ENS.sol"; // everything
import {IRegistry} from "ens-std/IRegistry.sol"; // or a single file
```

## Deployments

| | Address |
| --- | --- |
| `ENSV1` | `0x00000000000C2E074eC69A0dFb2997BA6C7d2e1e` (mainnet and all testnets) |
| `ENSV2_MAINNET` | `0x2553c09bE6447BeFfdB86FA622ad41fB8f77A91e` |
| `ENSV2_SEPOLIA` | `0xB458D6a3a77919449d03e7A6903C26827c1eC43f` |
| `UNIVERSAL_RESOLVER` | `0xeEeEEEeE14D718C2B47D9923Deab1335E144EeEe` (mainnet and Sepolia) |

These are free constants and a free function in `ENS.sol`, imported by name: `import {ENSV1, ENSV2} from "ens-std/ENS.sol";`.

`ENSV2()` picks the v2 root by `block.chainid` (null if unknown). Traversal functions always take the
registry as a parameter, so prefer accepting it as a constructor argument and using these as defaults:

```solidity
constructor(IRegistry root) {
    ROOT = address(root) == address(0) ? ENSV2() : root;
}
```

## Walking a name

DNS-encoded names are read leaf-first, but namehashing and registry traversal go root-first.
Instead of recursing, `NameCoder.labelOffsets()` validates the name once and returns each label's offset;
iterate it in reverse and read labels with the non-validating `labelAt()` / `labelhashAt()`:

```solidity
uint256[] memory v = NameCoder.labelOffsets(name, 0); // validates; reverts DNSDecodingFailed
bytes32 node;
for (uint256 i = v.length; i > 0; ) {
    uint256 off = v[--i]; // tld first, leaf last
    node = NameCoder.childhash(node, NameCoder.labelhashAt(name, off));
}
```

This has no recursion depth limit and is cheaper than the recursive upstream implementation
(`namehash` of 100 labels: ~50.6k vs ~59.5k gas).

## Development

```bash
forge build
forge test
```

- `test/InterfaceIds.t.sol` asserts every documented `Interface selector` in `src/` matches the compiled `type(I).interfaceId`.
- `test/LibResolutionFuzz.t.sol` fuzzes every `LibResolution` lookup over random names and random registry trees, against a plain-loop specification.
- `test/Umbrella.t.sol` checks that `ENS.sol` imports every file in `src/`.
- `forge test --mc BenchTest -vv` prints gas and depth comparisons.
- `python3 tools/check-upstream.py` checks the mirror against the pinned upstream commits.
