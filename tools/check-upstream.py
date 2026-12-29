#!/usr/bin/env python3
"""Check that ens-std mirrors its upstream sources exactly.

Fetches the pinned upstream commits into `.upstream/`, compiles each upstream definition next to our
copy in a scratch Foundry project, and checks:

  1. ABI: every function, event, and error (names, types, `indexed`, mutability) is identical.
  2. ERC-165: `type(I).interfaceId` is identical (catches functions moved within the hierarchy).
  3. Constants: every role/feature constant has the same name and value.

Usage: python3 tools/check-upstream.py        (exit code 1 on any mismatch)
"""

import json
import pathlib
import re
import shutil
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
WORK = ROOT / ".upstream"

# Pinned upstream commits. Bump these (and the README "Sources" table) when re-syncing.
UPSTREAM = {
    "v1": ("https://github.com/ensdomains/ens-contracts", "e2287fceb943ba06f4cace5c53bb01fa5c7521f1", "contracts"),
    "v2": ("https://github.com/ensdomains/contracts-v2", "b2a640dec5386593b31c848b640f63c20733ab3b", "contracts/src"),
    # contracts-v2 PR 421 (feat/shared-resolver), not merged: only for ISharedResolver.
    # Once it merges, bump "v2", map ISharedResolver to "v2", and delete this entry.
    "v2-pr421": ("https://github.com/ensdomains/contracts-v2", "606cba92257e5a546f7c9c7f75adce85bd9526fb", "contracts/src"),
    # the OpenZeppelin submodule pinned by contracts-v2
    "oz": ("https://github.com/OpenZeppelin/openzeppelin-contracts", "e4f70216d759d8e6a64144a9e1f7bbeed78e7079", "contracts"),
}

V1_PROFILES = [
    "IABIResolver", "IAddrResolver", "IAddressResolver", "ICompositeResolver", "IContentHashResolver",
    "IDNSRecordResolver", "IDNSZoneResolver", "IDataResolver", "IExtendedDNSResolver", "IExtendedResolver",
    "IHasAddressResolver", "IInterfaceResolver", "INameResolver", "IPubkeyResolver", "ISupportedDataKeys",
    "ITextResolver", "IVerifiableResolver", "IVersionableResolver",
]
V2_REGISTRY = [
    # IRegistry before IRegistryEvents: the two upstream files import each other
    "IRegistry", "IRegistryEvents", "IOwnedRegistry", "ITemporalRegistry", "ITokenizedRegistry",
    "IStandardRegistry", "IPermissionedRegistry", "IWrapperRegistry", "IWrapperRegistryInitializable",
    "IRegistryURIRenderer",
]
V2_UNIVERSAL_RESOLVER = ["IUniversalResolverExtended", "IENSIP15", "INormalizedUniversalResolver", "INormalizedUniversalResolverExtended"]
V2_SETTERS = ["IABISetter", "IAddressSetter", "IContenthashSetter", "IDataSetter", "IInterfaceSetter", "INameSetter", "ITextSetter"]

# our interface -> (repo, upstream file under the repo's source dir, upstream name)
INTERFACES = {
    **{n: ("v1", f"resolvers/profiles/{n}.sol", n) for n in V1_PROFILES},
    "IMulticallable": ("v1", "resolvers/IMulticallable.sol", "IMulticallable"),
    "IERC7996": ("v1", "utils/IERC7996.sol", "IERC7996"),
    "IRegistryV1": ("v1", "registry/ENS.sol", "ENS"),
    "IUniversalResolver": ("v1", "universalResolver/IUniversalResolver.sol", "IUniversalResolver"),
    **{n: ("v2", f"universalResolver/interfaces/{n}.sol", n) for n in V2_UNIVERSAL_RESOLVER},
    **{n: ("v2", f"registry/interfaces/{n}.sol", n) for n in V2_REGISTRY},
    **{n: ("v2", f"resolver/interfaces/setters/{n}.sol", n) for n in V2_SETTERS},
    "IRecordResolver": ("v2", "resolver/interfaces/IRecordResolver.sol", "IRecordResolver"),
    "ISharedResolver": ("v2-pr421", "resolver/interfaces/ISharedResolver.sol", "ISharedResolver"),
    "IPermissionedResolver": ("v2", "resolver/interfaces/IPermissionedResolver.sol", "IPermissionedResolver"),
    "IPermissionedResolverInitializable": ("v2", "resolver/interfaces/IPermissionedResolverInitializable.sol", "IPermissionedResolverInitializable"),
    "IEnhancedAccessControl": ("v2", "access-control/interfaces/IEnhancedAccessControl.sol", "IEnhancedAccessControl"),
    "IEACGrantInitializable": ("v2", "access-control/interfaces/IEACGrantInitializable.sol", "IEACGrantInitializable"),
    "IERC1155Singleton": ("v2", "erc1155/interfaces/IERC1155Singleton.sol", "IERC1155Singleton"),
    "IUnsafeTransferable": ("v2", "utils/interfaces/IUnsafeTransferable.sol", "IUnsafeTransferable"),
    "IContractName": ("v2", "reverse-registrar/interfaces/IContractName.sol", "IContractName"),
    "IContractNamer": ("v2", "reverse-registrar/interfaces/IContractNamer.sol", "IContractNamer"),
    "IERC165": ("oz", "utils/introspection/IERC165.sol", "IERC165"),
    "IERC1155": ("oz", "token/ERC1155/IERC1155.sol", "IERC1155"),
    "IERC1155MetadataURI": ("oz", "token/ERC1155/extensions/IERC1155MetadataURI.sol", "IERC1155MetadataURI"),
}

# our library -> upstream library; ABI (errors/events) and constants are compared,
# including constants and errors declared at file level next to the library
LIBRARIES = {
    "EIP3668": ("v1", "ccipRead/EIP3668.sol", "EIP3668"),
    "ENSIP19": ("v1", "utils/ENSIP19.sol", "ENSIP19"),
    "NameCoder": ("v1", "utils/NameCoder.sol", "NameCoder"),
    "LibResolution": ("v2", "universalResolver/libraries/LibResolution.sol", "LibResolution"),
    "ResolverFeatures": ("v1", "resolvers/ResolverFeatures.sol", "ResolverFeatures"),
    "EACBaseRolesLib": ("v2", "access-control/libraries/EACBaseRolesLib.sol", "EACBaseRolesLib"),
    "RegistryRolesLib": ("v2", "registry/libraries/RegistryRolesLib.sol", "RegistryRolesLib"),
    "PermissionedResolverLib": ("v2", "resolver/libraries/PermissionedResolverLib.sol", "PermissionedResolverLib"),
}

# ours only, with the reason
NOT_MIRRORED = {
    "LibIntrospection": "internal functions only; combines OZ ERC165Checker and ens-contracts ERC7996Checker",
}

# constants that exist upstream but are intentionally not copied: "Lib.NAME" -> reason
SKIP_CONSTANTS = {
    "ENSIP19.SLUG_ETH": "only used by the reverse name functions, which are not mirrored",
    "ENSIP19.SLUG_DEFAULT": "only used by the reverse name functions, which are not mirrored",
    "ENSIP19.TLD_REVERSE": "only used by the reverse name functions, which are not mirrored",
}

# intentional ABI differences: (name, "missing"|"extra", signature) -> reason
# keep in sync with the "Intentional differences" table in AGENTS.md
ALLOW_ABI = {
    ("NameCoder", "missing", "function ETH_NODE() view returns (bytes32)"): "ETH_NODE is internal; no external getter",
    ("ENSIP19", "missing", "error EmptyAddress()"): "only used by reverseName(), which is not mirrored",
}


def run(cmd, cwd):
    r = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True)
    if r.returncode != 0:
        sys.exit(f"$ {' '.join(cmd)}\n{r.stdout}{r.stderr}")
    return r.stdout


def fetch():
    for key, (url, sha, _) in UPSTREAM.items():
        d = WORK / key
        if (d / ".git").exists() and run(["git", "rev-parse", "HEAD"], d).strip() == sha:
            continue
        d.mkdir(parents=True, exist_ok=True)
        if not (d / ".git").exists():
            run(["git", "init", "-q"], d)
            run(["git", "remote", "add", "origin", url], d)
        print(f"fetching {key} @ {sha[:7]}")
        run(["git", "fetch", "-q", "--depth", "1", "origin", sha], d)
        run(["git", "checkout", "-q", "--force", "FETCH_HEAD"], d)


def src(key, path):
    return f"{key}/{UPSTREAM[key][2]}/{path}"


def our_definitions():
    """Map every interface/library name in src/ to its file."""
    defs = {}
    for f in sorted((ROOT / "src").glob("*.sol")):
        for kind, name in re.findall(r"^(interface|library)\s+(\w+)", f.read_text(), re.M):
            defs[name] = (kind, f.name)
    return defs


def constants(text, lib):
    """Constant names declared directly in `library lib { ... }`."""
    m = re.search(r"library\s+" + lib + r"\s*\{", text)
    body, depth, i = "", 1, m.end()
    while depth:
        c = text[i]
        depth += c == "{"
        depth -= c == "}"
        body += c
        i += 1
    return re.findall(r"^\s*\w+\s+(?:(?:internal|public|private)\s+)?constant\s+(\w+)", body, re.M)


def file_constants(text):
    """Constant names declared at file level (forge fmt and upstream both keep these unindented)."""
    return re.findall(r"^\w+\s+constant\s+(\w+)", text, re.M)


def file_errors(text):
    """Normalized `error` declarations at file level, which no contract ABI contains."""
    return {
        f"error {name}({', '.join(' '.join(p.split()) for p in params.split(','))})"
        for name, params in re.findall(r"^error\s+(\w+)\s*\(([^)]*)\)\s*;", text, re.M)
    }


def generate(defs):
    check = WORK / "check"
    check.mkdir(exist_ok=True)
    ours = WORK / "ours"
    if ours.exists():
        shutil.rmtree(ours)
    shutil.copytree(ROOT / "src", ours)

    (WORK / "foundry.toml").write_text(
        "\n".join(
            [
                "[profile.default]",
                'src = "check"',
                'test = "check"',
                'out = "out"',
                "libs = []",
                'solc_version = "0.8.30"',
                'evm_version = "cancun"',
                "auto_detect_remappings = false",
                "remappings = [",
                f'  "@openzeppelin/contracts/={src("oz", "")}",',
                f'  "@ens/contracts/={src("v1", "")}",',
                "]",
                "",
            ]
        )
    )

    imports, checks = [], []
    for ours_name, (key, path, up_name) in {**INTERFACES, **LIBRARIES}.items():
        imports.append(f'import {{{up_name} as Up_{ours_name}}} from "{src(key, path)}";')
        imports.append(f'import {{{ours_name} as Ours_{ours_name}}} from "ours/{defs[ours_name][1]}";')
    for name in INTERFACES:
        checks.append(f'        require(type(Ours_{name}).interfaceId == type(Up_{name}).interfaceId, "interfaceId: {name}");')

    problems = []
    skipped = set()
    for name, (key, path, up_name) in LIBRARIES.items():
        ours_file, up_file = f"ours/{defs[name][1]}", src(key, path)
        ours_text, up_text = (WORK / ours_file).read_text(), (WORK / up_file).read_text()

        ours_e, up_e = file_errors(ours_text), file_errors(up_text)
        problems += [f"{name}: missing  {e} (file level)" for e in sorted(up_e - ours_e)]
        problems += [f"{name}: extra    {e} (file level)" for e in sorted(ours_e - up_e)]

        ours_f, up_f = set(file_constants(ours_text)), set(file_constants(up_text))
        for c in sorted(ours_f & up_f):
            imports.append(f'import {{{c} as Up_{name}_{c}}} from "{up_file}";')
            imports.append(f'import {{{c} as Ours_{name}_{c}}} from "{ours_file}";')
            checks.append(f'        require(Ours_{name}_{c} == Up_{name}_{c}, "constant: {name}.{c}");')

        ours_c, up_c = set(constants(ours_text, name)), set(constants(up_text, up_name))
        for c in sorted((up_c - ours_c) | (up_f - ours_f)):
            if f"{name}.{c}" in SKIP_CONSTANTS:
                skipped.add(f"{name}.{c}")
            else:
                problems.append(f"{name}: missing constant {c}")
        for c in sorted(ours_f - up_f):
            problems.append(f"{name}: extra constant {c} (not upstream)")
        for c in sorted(ours_c - up_c):
            problems.append(f"{name}: extra constant {c} (not upstream)")
        for c in sorted(ours_c & up_c):
            checks.append(f'        require(Ours_{name}.{c} == Up_{name}.{c}, "constant: {name}.{c}");')
    for entry in sorted(set(SKIP_CONSTANTS) - skipped):
        problems.append(f"SKIP_CONSTANTS entry no longer needed: {entry}")

    (check / "Check.t.sol").write_text(
        "// SPDX-License-Identifier: MIT\npragma solidity ^0.8.24;\n\n"
        + "\n".join(imports)
        + "\n\ncontract UpstreamCheck {\n    function test_upstream() external pure {\n"
        + "\n".join(checks)
        + "\n    }\n}\n"
    )
    return problems


def signature(e):
    def params(ps):
        out = []
        for p in ps:
            t = p["type"]
            if "components" in p:
                t = t.replace("tuple", "(" + params(p["components"]) + ")")
            out.append(" ".join(x for x in [t, "indexed" if p.get("indexed") else "", p.get("name", "")] if x))
        return ", ".join(out)

    kind = e["type"]
    if kind in ("function", "event", "error"):
        s = f"{kind} {e['name']}({params(e.get('inputs', []))})"
        if kind == "function":
            s += f" {e['stateMutability']} returns ({params(e.get('outputs', []))})"
        if e.get("anonymous"):
            s += " anonymous"
        return s
    return kind


def abis():
    """(source path, contract name) -> ABI, from the build info of the scratch project."""
    out = {}
    for f in (WORK / "out" / "build-info").glob("*.json"):
        info = json.loads(f.read_text())
        for path, contracts in info.get("output", {}).get("contracts", {}).items():
            for name, c in contracts.items():
                out[(path, name)] = c["abi"]
    return out


def main():
    defs = our_definitions()
    problems = []
    for name, (kind, file) in defs.items():
        if name not in INTERFACES and name not in LIBRARIES and name not in NOT_MIRRORED:
            problems.append(f"{name} ({file}): not mapped to upstream; add it to INTERFACES/LIBRARIES or NOT_MIRRORED")

    for p in problems:
        print(f"  - {p}")  # report before compiling, in case the build fails

    fetch()
    problems += generate(defs)
    run(["forge", "build", "--root", str(WORK), "--build-info", "--force"], ROOT)

    built = abis()
    allowed = set()
    for name, (key, path, up_name) in {**INTERFACES, **LIBRARIES}.items():
        ours_abi = built.get((f"ours/{defs[name][1]}", name))
        up_abi = built.get((src(key, path), up_name))
        if ours_abi is None or up_abi is None:
            problems.append(f"{name}: missing ABI (ours={ours_abi is not None}, upstream={up_abi is not None})")
            continue
        a = {signature(e) for e in ours_abi}
        b = {signature(e) for e in up_abi}
        for kind, diff in (("missing", b - a), ("extra", a - b)):
            for s in sorted(diff):
                if (name, kind, s) in ALLOW_ABI:
                    allowed.add((name, kind, s))
                else:
                    problems.append(f"{name}: {kind:<8} {s}")

    for entry in sorted(set(ALLOW_ABI) - allowed):
        problems.append(f"ALLOW_ABI entry no longer needed: {entry}")

    r = subprocess.run(["forge", "test", "--root", str(WORK)], cwd=ROOT, capture_output=True, text=True)
    if r.returncode != 0:
        problems += [line.strip() for line in r.stdout.splitlines() if "FAIL" in line] or [r.stdout + r.stderr]

    total = len(INTERFACES) + len(LIBRARIES)
    if problems:
        print(f"\n{len(problems)} problem(s):")
        print("\n".join(f"  - {p}" for p in problems))
        sys.exit(1)
    print(f"ok: {len(INTERFACES)} interfaces and {len(LIBRARIES)} libraries ({total}) match upstream")
    for entry in sorted(allowed):
        print(f"  allowed: {entry[0]} {entry[1]} {entry[2]}  ({ALLOW_ABI[entry]})")


if __name__ == "__main__":
    main()
