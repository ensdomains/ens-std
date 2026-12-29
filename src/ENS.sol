// SPDX-License-Identifier: MIT
pragma solidity >=0.8.24;

/// @dev Single import for everything in ens-std:
///
///     import {ENSV2, LibResolution, NameCoder, IRegistry, ITextResolver} from "ens-std/ENS.sol";
///
///      Import individual files instead to target an older compiler:
///      interfaces, `EIP3668` and `ENSIP19` need `>=0.8.4`, `LibIntrospection` needs `>=0.8.13`,
///      and `NameCoder` / `LibResolution` need `>=0.8.24` with EVM `cancun` or later (`mcopy`).
///
///      Also declares the deployment addresses (`ENSV1`, `ENSV2_MAINNET`, `ENSV2_SEPOLIA`, `ENSV2()`,
///      `UNIVERSAL_RESOLVER`) as free constants and a free function, so they are imported by name
///      without a namespace.

import "./IStandards.sol";
import "./IResolverProfiles.sol";
import "./IContractNamer.sol";
import "./IEnhancedAccessControl.sol";
import "./IRegistry.sol";
import "./IRecordResolver.sol";
import "./IRegistryV1.sol";
import "./IUniversalResolver.sol";
import "./EIP3668.sol";
import "./ENSIP19.sol";
import "./LibIntrospection.sol";
import "./NameCoder.sol";
import "./LibResolution.sol";

////////////////////////////////////////////////////////////////////////
// Deployments
////////////////////////////////////////////////////////////////////////

/// @dev The ENSv1 registry. Same address on mainnet and all testnets.
IRegistryV1 constant ENSV1 = IRegistryV1(0x00000000000C2E074eC69A0dFb2997BA6C7d2e1e);

/// @dev The ENSv2 root registry on mainnet (chain 1).
IRegistry constant ENSV2_MAINNET = IRegistry(0x2553c09bE6447BeFfdB86FA622ad41fB8f77A91e);

/// @dev The ENSv2 root registry on Sepolia (chain 11155111).
IRegistry constant ENSV2_SEPOLIA = IRegistry(0xB458D6a3a77919449d03e7A6903C26827c1eC43f);

/// @dev The ENSv2 root registry for the current chain, or null if unknown.
///      `LibResolution` functions take the root as a parameter; prefer accepting it as a constructor
///      argument and using this only as a default, so forks, devnets, and redeploys work unchanged.
function ENSV2() view returns (IRegistry) {
    if (block.chainid == 1) return ENSV2_MAINNET;
    if (block.chainid == 11155111) return ENSV2_SEPOLIA;
    return IRegistry(address(0));
}

/// @dev The UniversalResolver: `UpgradableUniversalResolverProxy` from contracts-v2.
///      Same address on mainnet and Sepolia. The implementation behind the proxy supports every interface
///      in `IUniversalResolver.sol`; for the normalized variants, cast:
///      `INormalizedUniversalResolverExtended(address(UNIVERSAL_RESOLVER))`.
IUniversalResolverExtended constant UNIVERSAL_RESOLVER =
    IUniversalResolverExtended(0xeEeEEEeE14D718C2B47D9923Deab1335E144EeEe);
