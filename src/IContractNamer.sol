// SPDX-License-Identifier: MIT
pragma solidity >=0.8.4;

/// @dev Interfaces a contract can implement to receive a primary name.
///      Source: ensdomains/contracts-v2#post-audit-2 `contracts/src/reverse-registrar/interfaces/`.
///
///      `IContractNamer`: who may name this contract.
///      `IContractName`: the name this contract claims for itself.

/// @dev Interface selector: `0x6f3ff726`
interface IContractNamer {
    /// @notice Determine if an account is authorized to name this contract.
    ///         Called by reverse registrars.
    /// @param namer The address to check.
    /// @return `true` if authorized.
    function isContractNamer(address namer) external view returns (bool);
}

/// @dev Interface selector: `0x75d0c0dc`
interface IContractName {
    /// @notice The unverified ENS name for this contract, e.g "mycontract.eth".
    ///         Should not be invoked directly.
    ///         Must be verified through ENSIP-19.
    function contractName() external view returns (string memory);
}
