// SPDX-License-Identifier: MIT
pragma solidity >=0.8.24;

/// @dev Single import for everything in ens-core:
///
///     import {LibResolution, NameCoder, IRegistry, ITextResolver} from "ens-core/ENS.sol";
///
///      Import individual files instead to target an older compiler:
///      interfaces need `>=0.8.4`, `LibIntrospection` needs `>=0.8.13`,
///      and `NameCoder` / `LibResolution` need `>=0.8.24` with EVM `cancun` or later (`mcopy`).

import "./IStandards.sol";
import "./IResolverProfiles.sol";
import "./IEnhancedAccessControl.sol";
import "./IRegistry.sol";
import "./IPermissionedResolver.sol";
import "./IRegistryV1.sol";
import "./LibIntrospection.sol";
import "./NameCoder.sol";
import "./LibResolution.sol";
