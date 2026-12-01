// SPDX-License-Identifier: MIT
pragma solidity >=0.8.13;

import {IERC165, IERC7996} from "./IStandards.sol";

/// @dev Static checks for ERC-165 interfaces and ERC-7996 features.
///      ERC-165: equivalent to OpenZeppelin v5 `ERC165Checker`.
///      ERC-7996: port of ensdomains/ens-contracts#staging `contracts/utils/ERC7996Checker.sol`.
///
///      All checks use a 30k gas staticcall, never revert, and do not allocate memory.
library LibIntrospection {
    /// @dev Determine if `target` supports ERC-165.
    function supportsERC165(address target) internal view returns (bool) {
        return supportsInterfaceUnchecked(target, type(IERC165).interfaceId)
            && !supportsInterfaceUnchecked(target, 0xffffffff);
    }

    /// @dev Determine if `target` supports ERC-165 and `interfaceId`.
    function supportsInterface(address target, bytes4 interfaceId) internal view returns (bool) {
        return supportsERC165(target) && supportsInterfaceUnchecked(target, interfaceId);
    }

    /// @dev Determine if `target` supports `interfaceId` without checking ERC-165 support.
    function supportsInterfaceUnchecked(address target, bytes4 interfaceId) internal view returns (bool) {
        return _staticcallBool(target, IERC165.supportsInterface.selector, interfaceId);
    }

    /// @dev Determine if `target` supports ERC-7996 `featureId` without checking ERC-165 support.
    function supportsFeatureUnchecked(address target, bytes4 featureId) internal view returns (bool) {
        return _staticcallBool(target, IERC7996.supportsFeature.selector, featureId);
    }

    /// @dev Call `target.selector(arg)` with 30k gas and decode a `bool`.
    ///      Modified from OpenZeppelin v5 `ERC165Checker.supportsERC165InterfaceUnchecked()`.
    function _staticcallBool(address target, bytes4 selector, bytes4 arg) private view returns (bool) {
        bool success;
        uint256 returnSize;
        uint256 returnValue;
        assembly ("memory-safe") {
            mstore(0x00, selector)
            // clear the low-order bits, which may be dirty (eg. `bytes4(keccak256(...))`)
            mstore(0x04, shl(224, shr(224, arg)))
            // read returndata only after the call, since Yul evaluates arguments right-to-left
            success := staticcall(30000, target, 0x00, 0x24, 0x00, 0x20)
            returnSize := returndatasize()
            returnValue := mload(0x00)
        }
        return success && returnSize >= 0x20 && returnValue > 0;
    }
}
