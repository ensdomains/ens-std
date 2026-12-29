# AGENTS.md

Guidance for AI agents (and humans) working in `ensdomains/ens-std`.

## What this repo is

A dependency-free Solidity library that projects building on ENS import with one line:

```solidity
import {ENSV2, LibResolution, NameCoder, IRegistry, ITextResolver} from "ens-std/ENS.sol";
```

It mirrors the ENS interfaces and core libraries from two upstream repos, plus three OpenZeppelin interfaces:

| Key | Upstream | Pinned in |
| --- | --- | --- |
| v1 | `ensdomains/ens-contracts` (`staging`) | `tools/check-upstream.py` (`UPSTREAM`) |
| v2 | `ensdomains/contracts-v2` (`post-audit-2`) | same |
| v2-pr421 | `ensdomains/contracts-v2` PR 421 (`feat/shared-resolver`, unmerged), only for `ISharedResolver` | same |
| oz | `OpenZeppelin/openzeppelin-contracts` (the submodule pinned by v2) | same |

The README "Sources" table must list the same commits.

## Hard rules

1. **No dependencies.** Files in `src/` import only `./` files in `src/`. No OpenZeppelin, no `@ensdomains/*`, no `remappings.txt`.
2. **Everything is reachable from `src/ENS.sol`.** Every new file in `src/` must be imported there (`test/Umbrella.t.sol` enforces this). `ENS.sol` also declares the deployment addresses (`ENSV1`, `ENSV2_MAINNET`, `ENSV2_SEPOLIA`, `ENSV2()`, `UNIVERSAL_RESOLVER`) as free constants and a free function.
3. **Mirror upstream exactly.** For every interface and library copied from upstream, keep identical:
   - function, event, and error names, parameter names and types, `indexed` flags, mutability;
   - the inheritance hierarchy, so `type(I).interfaceId` matches (ERC-165);
   - constant names and values in role/feature libraries.

   `python3 tools/check-upstream.py` verifies all of this against the pinned commits and runs in CI. Run it after touching anything in `src/`. Formatting and NatSpec wording may differ; ABIs may not.
4. **Differences are explicit.** An upstream constant left out goes in `SKIP_CONSTANTS`. An intentional ABI difference goes in `ALLOW_ABI` in `tools/check-upstream.py` *and* in the table below; the check fails on stale entries.
5. **New definitions must be mapped.** Every `interface`/`library` in `src/` must appear in `INTERFACES`, `LIBRARIES`, or `NOT_MIRRORED` in `tools/check-upstream.py`, or the check fails.
6. **Document every interface selector.** Each interface carries `/// @dev Interface selector: \`0x…\``. `test/InterfaceIds.t.sol` asserts each one; add a case when adding an interface.
7. **Pragmas:** interfaces, `EIP3668` and `ENSIP19` `>=0.8.4`, `LibIntrospection` `>=0.8.13`, `NameCoder` / `LibResolution` / `ENS.sol` `>=0.8.24` (they use `mcopy`, EVM `cancun`+). Don't raise a floor without a reason.
8. **Provenance comments** name the upstream as `repo#branch path`, e.g. `ensdomains/contracts-v2#post-audit-2 \`contracts/src/...\``. Never write `@branch` in NatSpec: the compiler parses it as a tag.

## Intentional differences from upstream

Keep this list current; anything not listed here should match upstream.

| Here | Upstream | Why |
| --- | --- | --- |
| `IRegistryV1` | `ENS` (v1 `registry/ENS.sol`) | pairs with v2 `IRegistry`; frees `ENSV1` for the address constant |
| `IStandards.sol` (`IERC165`, `IERC1155`, `IERC1155MetadataURI`, `IERC7996`) | OpenZeppelin / v1 `utils` | ABI-identical copies, so there's no dependency |
| `NameCoder.ETH_NODE` is `internal` | `public` (ABI getter) | no external getter needed; allowed in `ALLOW_ABI` |
| `NameCoder.childhash(parent, labelHash)` | `NameCoder.namehash(bytes32, bytes32)` overload | clearer name |
| `NameCoder.labelOffsets` / `labelAt` / `labelhashAt` / `labelhash` | — | iterative cursor; replaces recursion |
| no `readLabel`, `extractLabel`, `prevLabel` | present in v1 `NameCoder` | use `nextLabel` + `labelAt` / `labelhashAt` |
| `NameCoder.countCodepoints(string)` | `StringUtils.strlen` (v1) | same semantics, including invalid UTF-8; moved into `NameCoder` |
| `LibResolution` is iterative | recursive | no depth limit, cheaper |
| `LibResolution.findResolver(IRegistry, …)` | `findResolver` + `findUnvalidatedResolver` | merged; always validates (ENSIP-10) |
| `LibResolution.findResolver(IRegistryV1, …)` validates (ENSIP-10) | v1 `RegistryUtils.findResolver` doesn't | consistent with v2 |
| `LibResolution.withVersion` | v2 `LibLabel.withVersion` | `LibLabel.id` is `uint256(NameCoder.labelhash(label))` |
| `ENSIP19` has only the coin type functions | also `reverseName`, `parse`, `parseNamespace`, `EmptyAddress`, `SLUG_*`, `TLD_REVERSE` | avoids mirroring `HexUtils`; use `UNIVERSAL_RESOLVER.reverse()` for primary names |
| `ENSIP19.coinTypeFromChain` | only in ens-contracts PR 562, not on `staging` | wanted before it merges |
| `LibIntrospection` | OZ `ERC165Checker` + v1 `ERC7996Checker` | merged; never reverts, no allocation |
| `PermissionedResolverLib.resource(string memory)` | `string calldata` | usable from memory and calldata |
| `ISharedResolver` | only in contracts-v2 PR 421, not on `post-audit-2` | wanted before it merges; ABI may still change |
| `IUniversalResolver.sol` consolidates the UniversalResolver interfaces | v1 `IUniversalResolver` + v2 `universalResolver/interfaces/` | v2 extends the v1 base, which is identical at v2's pinned ens-contracts commit |
| `UNIVERSAL_RESOLVER` in `ENS.sol` | contracts-v2 `UpgradableUniversalResolverProxy` deployment | same address on mainnet and Sepolia |

## Code conventions

- **Walking names:** validate once with `NameCoder.labelOffsets(name, offset)`, iterate it in reverse (root to leaf), and read with `labelAt` / `labelhashAt`. Don't re-validate per label, and don't recurse.
- **Assembly** must be memory-safe. Any assembly re-implementation of upstream logic gets a fuzz test against a plain Solidity reference in the test file (see `refOffsets`, `refDecode`, `refStrlen` in `test/NameCoder.t.sol`).
- **Untrusted calls** in `LibResolution` wrap reverts in `ResolutionError(registry, errorData)`.
- **Behaviour changes** to `LibResolution` must keep `test/LibResolutionFuzz.t.sol` (spec-based fuzzing over random registry trees) passing; update the spec there if the intended behaviour changes.
- Run `forge fmt` before committing; CI runs `forge fmt --check`.

## Commands

```bash
forge build
forge test
forge fmt
python3 tools/check-upstream.py          # mirror check (fetches upstream into .upstream/, git-ignored)
forge test --mc BenchTest -vv            # gas and depth numbers
```

## Syncing with upstream

1. Update the commit hashes in `UPSTREAM` in `tools/check-upstream.py` (for `oz`, use the OpenZeppelin submodule commit pinned by `contracts-v2`) and in the README "Sources" table.
   Also check whether contracts-v2 PR 421 has changed or merged. If it changed, bump `v2-pr421`; if it merged, map `ISharedResolver` to `v2`, delete the `v2-pr421` pin, and drop the "draft" notes in `src/IRecordResolver.sol`, the README, and this file.
   Likewise for ens-contracts PR 562 and `ENSIP19.coinTypeFromChain`. It is an `internal` function, so the check can't see it: compare the body by hand.
2. Run `python3 tools/check-upstream.py`. It lists every missing or extra function, event, error, and constant, and every interface ID mismatch.
3. Port the changes into the matching file in `src/`, keeping the differences listed above.
4. Repeat until the check passes, then run `forge test`.
