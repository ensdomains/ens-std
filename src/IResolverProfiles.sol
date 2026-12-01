// SPDX-License-Identifier: MIT
pragma solidity ^0.8.13;

/// @dev All ENS resolver profiles in one file.
///
///      Getter profiles are node-based and shared by ENSv1 and ENSv2 resolvers.
///      Source: ensdomains/ens-contracts#staging `contracts/resolvers/profiles/`.
///
///      Setter profiles are name-based (DNS-encoded) and used by ENSv2 record resolvers.
///      Source: ensdomains/contracts-v2#post-audit-2 `contracts/src/resolver/interfaces/setters/`.

////////////////////////////////////////////////////////////////////////
// Extended Resolution (ENSIP-10) & Features (ERC-7996)
////////////////////////////////////////////////////////////////////////

/// @notice ENSIP-10: Wildcard Resolution.
/// @dev Interface selector: `0x9061b923`
interface IExtendedResolver {
    function resolve(bytes memory name, bytes memory data) external view returns (bytes memory);
}

/// @notice Extended resolver with DNS context (ENSIP-17 / DNS gasless resolution).
/// @dev Interface selector: `0x8ef98a7e`
interface IExtendedDNSResolver {
    function resolve(bytes memory name, bytes memory data, bytes memory context) external view returns (bytes memory);
}

/// @notice A resolver that calls other resolvers.
/// @dev Interface selector: `0xeea330f9`
interface ICompositeResolver is IExtendedResolver {
    /// @notice Fetch the underlying resolver for `name`.
    ///         Callers should enable EIP-3668.
    ///
    /// * If `offchain`, additional information is necessary to locate `resolver`.
    /// * If `resolver` is null, `offchain` is irrelevant.
    ///
    /// @param name The DNS-encoded name.
    ///
    /// @return resolver The underlying resolver address.
    /// @return offchain `true` if `resolver` is offchain.
    function getResolver(bytes memory name) external view returns (address resolver, bool offchain);
}

/// @notice A resolver that uses a verifier.
/// @dev Interface selector: `0xed57d294`
interface IVerifiableResolver {
    /// @notice The verifier contract has changed.
    ///         Use `0x00` for any name.
    ///
    /// @param name The DNS-encoded name.
    /// @param verifier The new verifier contract.
    event VerifierChanged(bytes name, address verifier);

    /// @notice Get information about the verification process.
    ///         Use ERC-165 to determine the verifier type.
    ///
    /// @param name The DNS-encoded name.
    ///
    /// @return verifier The verifier contract.
    /// @return gateways The gateways used by the verifier.
    function verifierMetadata(bytes memory name) external view returns (address verifier, string[] memory gateways);
}

/// @dev Interface selector: `0x4fbf0433`
interface IMulticallable {
    function multicall(bytes[] calldata data) external returns (bytes[] memory results);

    function multicallWithNodeCheck(bytes32, bytes[] calldata data) external returns (bytes[] memory results);
}

/// @dev ERC-7996 feature identifiers for resolvers.
library ResolverFeatures {
    /// @notice Implements `resolve(multicall([...]))`.
    /// @dev Feature: `0x96b62db8`
    bytes4 internal constant RESOLVE_MULTICALL = bytes4(keccak256("eth.ens.resolver.extended.multicall"));

    /// @notice Returns the same records independent of name or node.
    /// @dev Feature: `0x86fb8da8`
    bytes4 internal constant SINGULAR = bytes4(keccak256("eth.ens.resolver.singular"));
}

////////////////////////////////////////////////////////////////////////
// Getter Profiles (node-based)
////////////////////////////////////////////////////////////////////////

/// @notice Interface for the legacy (ETH-only) addr function.
/// @dev Interface selector: `0x3b3b57de`
interface IAddrResolver {
    event AddrChanged(bytes32 indexed node, address a);

    /// Returns the address associated with an ENS node.
    /// @param node The ENS node to query.
    /// @return The associated address.
    function addr(bytes32 node) external view returns (address payable);
}

/// @notice Interface for the new (multicoin) addr function (ENSIP-9).
/// @dev Interface selector: `0xf1cb7e06`
interface IAddressResolver {
    event AddressChanged(bytes32 indexed node, uint256 coinType, bytes newAddress);

    function addr(bytes32 node, uint256 coinType) external view returns (bytes memory);
}

/// @dev Interface selector: `0x32f111d7`
interface IHasAddressResolver {
    /// @notice Determine if an addresss is stored for the coin type of the associated ENS node.
    /// @param node The node to query.
    /// @param coinType The coin type.
    /// @return True if the associated address is not empty.
    function hasAddr(bytes32 node, uint256 coinType) external view returns (bool);
}

/// @dev Interface selector: `0x59d1d43c`
interface ITextResolver {
    event TextChanged(bytes32 indexed node, string indexed indexedKey, string key, string value);

    /// Returns the text data associated with an ENS node and key.
    /// @param node The ENS node to query.
    /// @param key The text data key to query.
    /// @return The associated text data.
    function text(bytes32 node, string calldata key) external view returns (string memory);
}

/// @dev Interface selector: `0xbc1c58d1`
interface IContentHashResolver {
    event ContenthashChanged(bytes32 indexed node, bytes hash);

    /// Returns the contenthash associated with an ENS node.
    /// @param node The ENS node to query.
    /// @return The associated contenthash.
    function contenthash(bytes32 node) external view returns (bytes memory);
}

/// @dev Interface selector: `0x2203ab56`
interface IABIResolver {
    event ABIChanged(bytes32 indexed node, uint256 indexed contentType);

    /// Returns the ABI associated with an ENS node.
    /// Defined in EIP205.
    /// @param node The ENS node to query
    /// @param contentTypes A bitwise OR of the ABI formats accepted by the caller.
    /// @return contentType The content type of the return value
    /// @return data The ABI data
    function ABI(bytes32 node, uint256 contentTypes) external view returns (uint256, bytes memory);
}

/// @dev Interface selector: `0xc8690233`
interface IPubkeyResolver {
    event PubkeyChanged(bytes32 indexed node, bytes32 x, bytes32 y);

    /// Returns the SECP256k1 public key associated with an ENS node.
    /// Defined in EIP 619.
    /// @param node The ENS node to query
    /// @return x The X coordinate of the curve point for the public key.
    /// @return y The Y coordinate of the curve point for the public key.
    function pubkey(bytes32 node) external view returns (bytes32 x, bytes32 y);
}

/// @dev Interface selector: `0x691f3431`
interface INameResolver {
    event NameChanged(bytes32 indexed node, string name);

    /// Returns the name associated with an ENS node, for reverse records.
    /// Defined in EIP181.
    /// @param node The ENS node to query.
    /// @return The associated name.
    function name(bytes32 node) external view returns (string memory);
}

/// @dev Interface selector: `0x124a319c`
interface IInterfaceResolver {
    event InterfaceChanged(bytes32 indexed node, bytes4 indexed interfaceID, address implementer);

    /// Returns the address of a contract that implements the specified interface for this name.
    /// If an implementer has not been set for this interfaceID and name, the resolver will query
    /// the contract at `addr()`. If `addr()` is set, a contract exists at that address, and that
    /// contract implements EIP165 and returns `true` for the specified interfaceID, its address
    /// will be returned.
    /// @param node The ENS node to query.
    /// @param interfaceID The EIP 165 interface ID to check for.
    /// @return The address that implements this interface, or 0 if the interface is unsupported.
    function interfaceImplementer(bytes32 node, bytes4 interfaceID) external view returns (address);
}

/// @dev Interface selector: `0xecbfada3`
interface IDataResolver {
    /// @notice For a specific `node`, the data associated with a `key` has changed.
    event DataChanged(bytes32 indexed node, string indexed indexedKey, string key, bytes indexed indexedData);

    /// @notice For a specific `node`, get the data associated with the key, `key`.
    /// @param node The node (namehash) for which data is being fetched.
    /// @param key The key.
    /// @return The associated arbitrary `bytes` data.
    function data(bytes32 node, string calldata key) external view returns (bytes memory);
}

/// @dev Interface selector: `0x29fb1892`
interface ISupportedDataKeys {
    /// @notice For a specific `node`, get an array of supported data keys.
    /// @param node The node (namehash).
    /// @return The keys for which we have associated data.
    function supportedDataKeys(bytes32 node) external view returns (string[] memory);
}

/// @dev Interface selector: `0xa8fa5682`
interface IDNSRecordResolver {
    // DNSRecordChanged is emitted whenever a given node/name/resource's RRSET is updated.
    event DNSRecordChanged(bytes32 indexed node, bytes name, uint16 resource, bytes record);
    // DNSRecordDeleted is emitted whenever a given node/name/resource's RRSET is deleted.
    event DNSRecordDeleted(bytes32 indexed node, bytes name, uint16 resource);

    /// Obtain a DNS record.
    /// @param node the namehash of the node for which to fetch the record
    /// @param name the keccak-256 hash of the fully-qualified name for which to fetch the record
    /// @param resource the ID of the resource as per https://en.wikipedia.org/wiki/List_of_DNS_record_types
    /// @return the DNS record in wire format if present, otherwise empty
    function dnsRecord(bytes32 node, bytes32 name, uint16 resource) external view returns (bytes memory);
}

/// @dev Interface selector: `0x5c98042b`
interface IDNSZoneResolver {
    // DNSZonehashChanged is emitted whenever a given node's zone hash is updated.
    event DNSZonehashChanged(bytes32 indexed node, bytes lastzonehash, bytes zonehash);

    /// zonehash obtains the hash for the zone.
    /// @param node The ENS node to query.
    /// @return The associated contenthash.
    function zonehash(bytes32 node) external view returns (bytes memory);
}

/// @dev Interface selector: `0xd700ff33`
interface IVersionableResolver {
    event VersionChanged(bytes32 indexed node, uint64 newVersion);

    function recordVersions(bytes32 node) external view returns (uint64);
}

////////////////////////////////////////////////////////////////////////
// Setter Profiles (name-based, ENSv2)
////////////////////////////////////////////////////////////////////////

/// @dev Interface selector: `0xd26f550e`
interface IABISetter {
    /// @notice ABI was changed.
    /// @param recordId The record ID.
    /// @param contentType The ABI content type.
    event ABIUpdated(uint256 indexed recordId, uint256 indexed contentType);

    /// @notice The content type must be a single bit.
    /// @dev Error selector: `0x5742bb26`
    error InvalidContentType(uint256 contentType);

    /// @notice Set ABI for `contentType`.
    /// @param name The DNS-encoded name.
    /// @param contentType The ABI content type.
    /// @param data The ABI data.
    function setABI(bytes calldata name, uint256 contentType, bytes calldata data) external;
}

/// @dev Interface selector: `0xb4436dde`
interface IAddressSetter {
    /// @notice Address was changed.
    /// @param recordId The record ID.
    /// @param coinType The coin type.
    /// @param addressBytes The encoded address.
    event AddressUpdated(uint256 indexed recordId, uint256 coinType, bytes addressBytes);

    /// @notice Address was not 0 or 20 bytes.
    /// @dev Error selector: `0x8d666f60`
    error InvalidEVMAddress(bytes addressBytes);

    /// @notice Set address for `coinType`.
    /// @param name The DNS-encoded name.
    /// @param coinType The coin type.
    /// @param addressBytes The encoded address.
    function setAddress(bytes calldata name, uint256 coinType, bytes calldata addressBytes) external;
}

/// @dev Interface selector: `0xc5d7badd`
interface IContenthashSetter {
    /// @notice Contenthash was changed.
    /// @param recordId The record ID.
    /// @param hash The content hash.
    event ContenthashUpdated(uint256 indexed recordId, bytes hash);

    /// @notice Set contenthash.
    /// @param name The DNS-encoded name.
    /// @param hash The content hash.
    function setContenthash(bytes calldata name, bytes calldata hash) external;
}

/// @dev Interface selector: `0xeb4b73bb`
interface IDataSetter {
    /// @notice Data was changed.
    /// @param recordId The record ID.
    /// @param keyHash The hash of `key`.
    /// @param key The data key.
    /// @param value The data value.
    event DataUpdated(uint256 indexed recordId, string indexed keyHash, string key, bytes value);

    /// @notice Set data for `key`.
    /// @param name The DNS-encoded name.
    /// @param key The data key.
    /// @param value The data value.
    function setData(bytes calldata name, string calldata key, bytes calldata value) external;
}

/// @dev Interface selector: `0x9ce8c375`
interface IInterfaceSetter {
    /// @notice Interface was changed.
    /// @param recordId The record ID.
    /// @param interfaceId The EIP-165 interface ID.
    /// @param implementer The address of the contract that implements the interface.
    event InterfaceUpdated(uint256 indexed recordId, bytes4 indexed interfaceId, address implementer);

    /// @notice Set implementer for `interfaceId`.
    /// @param name The DNS-encoded name.
    /// @param interfaceId The EIP-165 interface ID.
    /// @param implementer The address of the contract that implements the interface.
    function setInterface(bytes calldata name, bytes4 interfaceId, address implementer) external;
}

/// @dev Interface selector: `0x0ce0112a`
interface INameSetter {
    /// @notice Primary name was changed.
    /// @param recordId The record ID.
    /// @param primaryName The primary name.
    event NameUpdated(uint256 indexed recordId, string primaryName);

    /// @notice Set primary name.
    /// @param name The DNS-encoded name.
    /// @param primaryName The primary name.
    function setName(bytes calldata name, string calldata primaryName) external;
}

/// @dev Interface selector: `0xc7279f88`
interface ITextSetter {
    /// @notice Text was changed.
    /// @param recordId The record ID.
    /// @param keyHash The hash of `key`.
    /// @param key The text key.
    /// @param value The text value.
    event TextUpdated(uint256 indexed recordId, string indexed keyHash, string key, string value);

    /// @notice Set text for `key`.
    /// @param name The DNS-encoded name.
    /// @param key The text key.
    /// @param value The text value.
    function setText(bytes calldata name, string calldata key, string calldata value) external;
}
