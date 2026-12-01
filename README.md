# ens-core

Dependency-free Solidity interfaces and core libraries for **ENSv1** and **ENSv2**.

Everything in `src/` imports only from `src/` — no OpenZeppelin, no `@ensdomains/*`.

## Sources

| Upstream | Branch | Commit |
| --- | --- | --- |
| [ensdomains/contracts-v2](https://github.com/ensdomains/contracts-v2) | `post-audit-2` | `b2a640d` |
| [ensdomains/ens-contracts](https://github.com/ensdomains/ens-contracts) | `staging` | `e2287fc` |

## Layout

| File | Contents |
| --- | --- |
| `IResolverProfiles.sol` | Every resolver profile: v1/shared getters (`IAddrResolver`, `IAddressResolver`, `ITextResolver`, `IContentHashResolver`, `IABIResolver`, `IPubkeyResolver`, `INameResolver`, `IInterfaceResolver`, `IDataResolver`, `IDNS*`, …), `IExtendedResolver`, `ICompositeResolver`, `IVerifiableResolver`, `IMulticallable`, `ResolverFeatures`, and v2 name-based setters (`IAddressSetter`, `ITextSetter`, …) |
| `IRegistry.sol` | Every v2 registry profile: `IRegistry`, `IRegistryEvents`, `IOwnedRegistry`, `ITemporalRegistry`, `ITokenizedRegistry`, `IStandardRegistry`, `IPermissionedRegistry`, `IWrapperRegistry`, `IRegistryURIRenderer`, `IERC1155Singleton`, `RegistryRolesLib` |
| `IPermissionedResolver.sol` | v2 `IRecordResolver`, `IPermissionedResolver`, initializer, `PermissionedResolverLib` roles |
| `IEnhancedAccessControl.sol` | v2 EAC interface, `Grant`, `EACBaseRolesLib` |
| `ENS.sol` | v1 registry (`ENS`) |
| `IStandards.sol` | ABI-identical `IERC165`, `IERC1155`, `IERC1155MetadataURI`, `IERC7996` |
| `NameCoder.sol` | Standalone DNS-encoding library: `encode`/`decode`, `namehash`, `labelhash`, `childhash`, `labelOffsets` cursor (uses `mcopy`) |
| `LibRegistry.sol` | Iterative v2 registry traversal (port of `LibResolution`, formerly `LibRegistry`), `withVersion` (from `LibLabel`), and v1 `findResolver(ENS, …)` |
| `LibIntrospection.sol` | Non-reverting ERC-165 `supportsInterface` / ERC-7996 `supportsFeature` checks |

## Requirements

- `NameCoder` / `LibRegistry`: solc `^0.8.24`, EVM `cancun` or later (`mcopy`).
- Interfaces: solc `^0.8.13`.

## Usage

```bash
forge install <org>/ens-core
```

```solidity
import {IRegistry} from "ens-core/src/IRegistry.sol";
import {ITextResolver, IAddressResolver} from "ens-core/src/IResolverProfiles.sol";
import {NameCoder} from "ens-core/src/NameCoder.sol";
import {LibRegistry} from "ens-core/src/LibRegistry.sol";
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
(`namehash` of 100 labels: ~50.6k vs ~59.5k gas; see `test/bench/`).

## Development

```bash
forge build
forge test
```

- `test/InterfaceIds.t.sol` asserts every documented `Interface selector` in `src/` matches the compiled `type(I).interfaceId`.
- `test/Differential.t.sol` fuzzes the iterative `NameCoder` / `LibRegistry` against the recursive reference in `test/reference/`.
- `forge test --mc BenchTest -vv` prints gas and depth comparisons.
