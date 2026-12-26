# SPDX-License-Identifier: GPL-3.0-or-later
"""Writes the backup test vectors in test/fixtures/backup/ (development only).

An implementation independent of the app (argon2-cffi, the reference Argon2
C library, and pyca/cryptography, OpenSSL) for the export format of
docs/adr/0039-export-kdf-and-cipher.md and
docs/adr/0040-export-file-layout-and-versioning.md. It is committed so the
vectors can be checked and made again, and is not run in CI. Run it from the
repository root:

    uv run --python 3.12 --with argon2-cffi==25.1.0 \\
        --with cryptography==46.0.3 --with jsonschema==4.25.1 \\
        tool/backup-vectors.py

It first checks the published vectors (RFC 9106 section 5.3 and the 256-bit
cases of the McGrew-Viega GCM specification) against both libraries, then
writes the container vectors and the sample exports, and checks every sample
against docs/export/zadrya-export-v1.schema.json with the `jsonschema`
package: each valid sample must pass, each invalid one must give exactly
its one expected violation, and each refused one must pass the schema (it
breaks a rule of ADR 0040 that a schema cannot state). Every salt and nonce here is fixed so that the
output is the same on every run; the app draws fresh ones for every export.
The full Argon2id parameters are used throughout (about 0.1 s each here).
"""
import base64
import gzip
import importlib.metadata
import json
import os
import re
import struct
import sys

import jsonschema
from argon2.low_level import ARGON2_VERSION, Type, ffi, hash_secret_raw, lib
from cryptography.hazmat.primitives.ciphers.aead import AESGCM

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "test", "fixtures", "backup")
SCHEMA = os.path.join(ROOT, "docs", "export", "zadrya-export-v1.schema.json")
SOURCE = "tool/backup-vectors.py"
ADR_KDF = "docs/adr/0039-export-kdf-and-cipher.md"
ADR_LAYOUT = "docs/adr/0040-export-file-layout-and-versioning.md"
ADR_REMINDERS = "docs/adr/0054-reminder-model-and-planner.md, Model"

MAGIC = b"ZDRY"
HEADER = struct.Struct(">4sBBBIIBB16s12s")
assert HEADER.size == 45
TAG_LENGTH = 16
DEFAULT = {"m": 65536, "t": 3, "p": 1}


def version(package):
    return importlib.metadata.version(package)


def h(data):
    return data.hex()


def b64(data):
    return base64.b64encode(data).decode("ascii")


def write_json(name, document):
    path = os.path.join(OUT, name)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as file:
        json.dump(document, file, indent=2, ensure_ascii=False)
        file.write("\n")


# ---- Argon2id

def argon2id_full(password, salt, secret, ad, m, t, p, length):
    """Argon2id v1.3 with the secret and associated data, which the high level
    API of argon2-cffi leaves out, through the C library's argon2_ctx."""
    out = ffi.new("uint8_t[]", length)
    keep = [ffi.new("uint8_t[]", bytes(x) or b"\0") for x in (password, salt, secret, ad)]
    ctx = ffi.new(
        "argon2_context *",
        {
            "out": out, "outlen": length,
            "pwd": keep[0], "pwdlen": len(password),
            "salt": keep[1], "saltlen": len(salt),
            "secret": keep[2] if secret else ffi.NULL, "secretlen": len(secret),
            "ad": keep[3] if ad else ffi.NULL, "adlen": len(ad),
            "t_cost": t, "m_cost": m, "lanes": p, "threads": p,
            "version": ARGON2_VERSION,
            "allocate_cbk": ffi.NULL, "free_cbk": ffi.NULL,
            "flags": lib.ARGON2_DEFAULT_FLAGS,
        },
    )
    result = lib.argon2_ctx(ctx, Type.ID.value)
    if result != lib.ARGON2_OK:
        raise RuntimeError(ffi.string(lib.argon2_error_message(result)))
    return bytes(ffi.buffer(out, length))


def derive(password, salt, m, t, p):
    return hash_secret_raw(password, salt, t, m, p, 32, Type.ID, version=19)


def argon2_vectors():
    rfc = {
        "name": "RFC 9106 section 5.3, Argon2id",
        "password": "01" * 32, "salt": "02" * 16,
        "secret": "03" * 8, "associatedData": "04" * 12,
        "memoryKiB": 32, "iterations": 3, "parallelism": 4, "tagLength": 32,
        "tag": "0d640df58d78766c08c037a34a8b53c9d01ef0452d75b65eb52520e96b01e659",
        "source": "RFC 9106 (Argon2), section 5.3: the Argon2id test vector, version 0x13",
    }
    computed = argon2id_full(
        bytes.fromhex(rfc["password"]), bytes.fromhex(rfc["salt"]),
        bytes.fromhex(rfc["secret"]), bytes.fromhex(rfc["associatedData"]),
        rfc["memoryKiB"], rfc["iterations"], rfc["parallelism"], rfc["tagLength"],
    )
    assert h(computed) == rfc["tag"], "argon2-cffi disagrees with RFC 9106"

    cases = [rfc]
    ours = [
        ("the export parameters, an ASCII password", "correct horse battery", DEFAULT),
        ("the export parameters, a password with an accent (NFC)", "contraseña segura", DEFAULT),
        ("the export parameters, the same password decomposed (NFD)", "contraseña segura", DEFAULT),
        ("the largest memory and lanes a reader accepts", "correct horse battery", {"m": 262144, "t": 3, "p": 4}),
        ("the most iterations a reader accepts", "correct horse battery", {"m": 65536, "t": 10, "p": 1}),
    ]
    salt = bytes(range(0x10, 0x20))
    for name, password, params in ours:
        raw = password.encode("utf-8")
        cases.append({
            "name": name,
            "password": h(raw), "salt": h(salt), "secret": "", "associatedData": "",
            "memoryKiB": params["m"], "iterations": params["t"],
            "parallelism": params["p"], "tagLength": 32,
            "tag": h(derive(raw, salt, params["m"], params["t"], params["p"])),
            "source": f"{SOURCE}: argon2-cffi {version('argon2-cffi')} (the reference C library); "
                      f"{ADR_KDF}: Argon2id v1.3, the password as its UTF-8 bytes",
        })
    nfc, nfd = cases[2]["tag"], cases[3]["tag"]
    assert nfc != nfd, "NFC and NFD must give different keys (no normalization)"
    write_json("argon2id_vectors.json", {
        "$comment": "Argon2id v1.3 (type 2, version 0x13) vectors for DartArgon2id. Bytes are lowercase hexadecimal; memoryKiB is the m parameter in 1 KiB blocks. 'secret' and 'associatedData' are Argon2's K and X inputs, empty in the export format. The NFC and NFD cases show that the password is not normalized (ADR 0039).",
        "cases": cases,
    })


# ---- AES-256-GCM

def gcm_vectors():
    k13 = "00" * 32
    k15 = "feffe9928665731c6d6a8f9467308308" * 2
    p15 = ("d9313225f88406e5a55909c5aff5269a86a7a9531534f7da2e4c303d8a318a72"
           "1c3c0c95956809532fcf0e2449a6b525b16aedf5aa0de657ba637b391aafd255")
    p16 = p15[:120]
    a16 = "feedfacedeadbeeffeedfacedeadbeefabaddad2"
    cases = [
        (13, k13, "00" * 12, "", "", "", "530f8afbc74536b9a963b4f1c4cb738b"),
        (14, k13, "00" * 12, "00" * 16, "", "cea7403d4d606b6e074ec5d3baf39d18",
         "d0d1c8a799996bf0265b98b5d48ab919"),
        (15, k15, "cafebabefacedbaddecaf888", p15, "",
         "522dc1f099567d07f47f37a32a84427d643a8cdcbfe5c0c97598a2bd2555d1aa"
         "8cb08e48590dbb3da7b08b1056828838c5f61e6393ba7a0abcc9f662898015ad",
         "b094dac5d93471bdec1a502270e3cc6c"),
        (16, k15, "cafebabefacedbaddecaf888", p16, a16,
         "522dc1f099567d07f47f37a32a84427d643a8cdcbfe5c0c97598a2bd2555d1aa"
         "8cb08e48590dbb3da7b08b1056828838c5f61e6393ba7a0abcc9f662",
         "76fc6ece0f4e1768cddf8853bb2d551b"),
        (17, k15, "cafebabefacedbad", p16, a16,
         "c3762df1ca787d32ae47c13bf19844cbaf1ae14d0b976afac52ff7d79bba9de0"
         "feb582d33934a4f0954cc2363bc73f7862ac430e64abe499f47c9b1f",
         "3a337dbf46a792c45e454913fe2ea8f2"),
        (18, k15,
         "9313225df88406e555909c5aff5269aa6a7a9538534f7da1e4c303d2a318a728"
         "c3c0c95156809539fcf0e2429a6b525416aedbf5a0de6a57a637b39b",
         p16, a16,
         "5a8def2f0c9e53f1f75d7853659e2a20eeb2b22aafde6419a058ab4f6f746bf4"
         "0fc0c3b780f244452da3ebf1c5d82cdea2418997200ef82e44ae7e3f",
         "a44a8266ee1c8eb0c8b5d4cf5ae9f19a"),
    ]
    out = []
    for number, key, iv, plain, aad, cipher, tag in cases:
        sealed = AESGCM(bytes.fromhex(key)).encrypt(
            bytes.fromhex(iv), bytes.fromhex(plain), bytes.fromhex(aad) or None)
        assert h(sealed) == cipher + tag, f"OpenSSL disagrees with test case {number}"
        out.append({
            "name": f"test case {number}",
            "key": key, "nonce": iv, "plaintext": plain, "associatedData": aad,
            "ciphertext": cipher, "tag": tag,
            "nonceUsedByFormat": len(iv) == 24,
            "source": f"McGrew and Viega, The Galois/Counter Mode of Operation (GCM), "
                      f"revised 2005, Appendix B, Test Case {number} (AES-256)",
        })
    write_json("aes_gcm_vectors.json", {
        "$comment": "AES-256-GCM vectors for DartAesGcm with a 16-byte tag. Bytes are lowercase hexadecimal. Only the 12-byte nonce is used by the export format (nonceUsedByFormat); test cases 17 and 18 (8 and 60 bytes, hashed into the counter by GHASH) are kept to show the cipher is the standard one.",
        "cases": out,
    })


# ---- container

def header(m=65536, t=3, p=1, salt=None, nonce=None, version=1, kdf=1, cipher=1,
           reserved=0, magic=MAGIC):
    return HEADER.pack(magic, version, kdf, cipher, m, t, p, reserved, salt, nonce)


def seal(password, plaintext_gz, salt, nonce, **params):
    head = header(salt=salt, nonce=nonce, **params)
    key = derive(password.encode("utf-8"), salt, params.get("m", 65536),
                 params.get("t", 3), params.get("p", 1))
    return head + AESGCM(key).encrypt(nonce, plaintext_gz, head), key


def compress(text):
    packed = bytearray(gzip.compress(text.encode("utf-8"), compresslevel=9, mtime=0))
    # The operating system byte of the gzip header, which zlib sets to the
    # platform it was built for: fixed, so the output is the same everywhere.
    packed[9] = 0x13
    return bytes(packed)


def container_vectors(samples):
    minimal = samples["minimal"]
    every = samples["every-table"]
    valid_specs = [
        ("the export parameters, an ASCII password", "correct horse battery", minimal, {}),
        ("the export parameters, a password with an accent (NFC)", "contraseña segura", minimal, {}),
        ("the same password decomposed (NFD) gives another file", "contraseña segura", minimal, {}),
        ("a password with an emoji and every table", "tortuga 🐢 lenta", every, {}),
        ("the largest memory and lanes a reader accepts", "correct horse battery", minimal,
         {"m": 262144, "p": 4}),
        ("the most iterations a reader accepts", "correct horse battery", minimal, {"t": 10}),
    ]
    valid = []
    for i, (name, password, text, params) in enumerate(valid_specs):
        salt = bytes([0x20 + i] * 8 + list(range(8)))
        nonce = bytes([0x40 + i] * 4 + list(range(8)))
        gz = compress(text)
        file, key = seal(password, gz, salt, nonce, **params)
        valid.append({
            "name": name,
            "password": password, "passwordUtf8": h(password.encode("utf-8")),
            "salt": h(salt), "nonce": h(nonce),
            "memoryKiB": params.get("m", 65536), "iterations": params.get("t", 3),
            "parallelism": params.get("p", 1),
            "key": h(key),
            "json": text,
            "plaintextGzipBase64": b64(gz),
            "fileBase64": b64(file),
            "source": f"{SOURCE}: argon2-cffi {version('argon2-cffi')} and pyca/cryptography "
                      f"{version('cryptography')}; {ADR_KDF}; {ADR_LAYOUT}",
        })
    base = valid[0]
    file = base64.b64decode(base["fileBase64"])
    salt, nonce = bytes.fromhex(base["salt"]), bytes.fromhex(base["nonce"])
    password = base["password"]

    def with_header(**changes):
        return header(salt=salt, nonce=nonce, **changes) + file[HEADER.size:]

    def flip(data, index):
        return data[:index] + bytes([data[index] ^ 0x01]) + data[index + 1:]

    def reseal(plaintext):
        return seal(password, plaintext, salt, nonce)[0]

    newer_json = json.loads(minimal)
    newer_json["formatVersion"] = 2
    newer = json.dumps(newer_json, ensure_ascii=False, indent=2) + "\n"
    two_members = compress(minimal) + compress("")
    bad = [
        ("an empty file", b"", "truncated", "shorter than the header and the tag"),
        ("the first two bytes of the magic", b"ZD", "truncated",
         "a prefix of ZDRY that is shorter than the header and the tag"),
        ("a short JSON document", b"{}", "notZadrya",
         "the first min(4, length) bytes are checked against ZDRY before the length"),
        ("the header alone", file[:HEADER.size], "truncated", "shorter than the header and the tag"),
        ("one byte short of a header and a tag", file[:HEADER.size + TAG_LENGTH - 1], "truncated",
         "shorter than the header and the tag"),
        ("another magic", b"ZDRX" + file[4:], "notZadrya",
         "the first min(4, length) bytes are checked against ZDRY before the length"),
        ("a newer container version", with_header(version=2), "newerContainer",
         "a newer container version is refused before any key derivation"),
        ("container version zero", with_header(version=0), "unsupportedHeader",
         "no container version below 1 exists"),
        ("an unknown KDF", with_header(kdf=2), "unsupportedHeader", "KDF id 1 is Argon2id v1.3"),
        ("an unknown cipher", with_header(cipher=2), "unsupportedHeader", "cipher id 1 is AES-256-GCM"),
        ("a reserved byte that is not zero", with_header(reserved=1), "unsupportedHeader",
         "the reserved byte is 0"),
        ("memory below 64 MiB", with_header(m=65535), "parametersOutOfRange", "m from 65536 to 262144 KiB"),
        ("memory above 256 MiB", with_header(m=262145), "parametersOutOfRange", "m from 65536 to 262144 KiB"),
        ("memory of 4 GiB", with_header(m=4194304), "parametersOutOfRange", "m from 65536 to 262144 KiB"),
        ("two iterations", with_header(t=2), "parametersOutOfRange", "t from 3 to 10"),
        ("eleven iterations", with_header(t=11), "parametersOutOfRange", "t from 3 to 10"),
        ("no lanes", with_header(p=0), "parametersOutOfRange", "p from 1 to 4"),
        ("five lanes", with_header(p=5), "parametersOutOfRange", "p from 1 to 4"),
        ("a changed salt byte", flip(file, 20), "authenticationFailed", "the header is the AAD"),
        ("a changed nonce byte", flip(file, 40), "authenticationFailed", "the header is the AAD"),
        ("a changed memory parameter inside the range", with_header(m=65537), "authenticationFailed",
         "the header is the AAD"),
        ("a changed ciphertext byte", flip(file, HEADER.size), "authenticationFailed",
         "AES-256-GCM authenticates the ciphertext"),
        ("a changed tag byte", flip(file, len(file) - 1), "authenticationFailed",
         "AES-256-GCM authenticates the ciphertext"),
        ("a missing last byte", file[:-1], "authenticationFailed", "the tag is the last 16 bytes"),
        ("a byte appended", file + b"\0", "authenticationFailed", "the tag is the last 16 bytes"),
        ("the wrong password", None, "authenticationFailed", "the key comes from the password"),
        ("a plaintext that is not gzip", reseal(minimal.encode("utf-8")), "corruptPlaintext",
         "the plaintext is gzip"),
        ("two gzip members", reseal(two_members), "corruptPlaintext",
         "the plaintext is exactly one gzip member"),
        ("a gzip member with bytes after it", reseal(compress(minimal) + b"\0"), "corruptPlaintext",
         "the plaintext is exactly one gzip member"),
        ("a gzip member with a wrong CRC", reseal(flip(compress(minimal), len(compress(minimal)) - 8)),
         "corruptPlaintext", "the gzip trailer is checked"),
        ("JSON that is not strict", reseal(compress('{"formatVersion": 1, "formatVersion": 1}')),
         "invalidJson", "the JSON is read with parseStrictJson"),
        ("a newer formatVersion", reseal(compress(newer)), "newerFormat",
         "a newer formatVersion is refused before the schema"),
    ]
    invalid = []
    for name, data, error, why in bad:
        case_password = password
        if data is None:
            data, case_password = file, "correct horse batterz"
        invalid.append({
            "name": name, "password": case_password, "fileBase64": b64(data), "expect": error,
            "source": f"{ADR_LAYOUT}: {why}" if error not in ("parametersOutOfRange",)
                      else f"{ADR_KDF}: on read, {why}",
        })
    write_json("container_vectors.json", {
        "$comment": "Complete .zadrya files made by tool/backup-vectors.py, independently of the app. 'valid': the password (and its exact UTF-8 bytes), the fixed salt and nonce, the Argon2id parameters, the derived key, the exact JSON text, its gzip bytes (compresslevel 9, mtime 0: a writer's gzip bytes are not part of the format, so a writer test passes plaintextGzipBase64 to the encryption) and the whole file. 'invalid': files a reader refuses, each derived from the first valid case with one change, and 'expect', the refusal (ADR 0040, Reading): truncated, notZadrya, newerContainer, unsupportedHeader, parametersOutOfRange, authenticationFailed, corruptPlaintext, invalidJson or newerFormat.",
        "headerLength": HEADER.size,
        "tagLength": TAG_LENGTH,
        "valid": valid,
        "invalid": invalid,
    })


# ---- sample exports

def uuid(n):
    return f"019ad2a0-0000-7000-8000-{n:012x}"


def every_table():
    experience = uuid(0xE1)
    return {
        "formatVersion": 1,
        "exportedAt": 1765497600000,
        "appVersion": "0.1.0",
        "datasetVersion": "1.0.0",
        "experiences": [{
            "id": experience,
            "title": "Festival night",
            "locationText": "Valencia",
            "notes": "Water every hour.",
            "isFavorite": True,
            "createdAt": 1764540900000,
            "sortAt": 1764540900000,
            "ingestions": [
                {
                    "id": uuid(1), "substanceRef": "MDMA", "route": "oral",
                    "dose": 100, "units": "mg", "isEstimate": True, "estimateDeviation": 10.5,
                    "startAt": 1764540900000, "endAt": None, "tz": "Europe/Madrid",
                    "stomach": "empty", "consumerName": None, "notes": "",
                    "isPlanned": False, "customUnitId": None,
                },
                {
                    "id": uuid(2), "substanceRef": uuid(0xC5), "route": "nasal spray",
                    "dose": 2, "units": "spray", "isEstimate": False, "estimateDeviation": None,
                    "startAt": 1764544500000, "endAt": 1764545400000,
                    "tz": "America/Argentina/Buenos_Aires", "stomach": None,
                    "consumerName": "Álex", "notes": "Shared bottle.",
                    "isPlanned": False, "customUnitId": uuid(0xC0),
                },
                {
                    "id": uuid(3), "substanceRef": "MDMA", "route": "oral",
                    "dose": None, "units": "mg", "isEstimate": False, "estimateDeviation": None,
                    "startAt": 1764555300000, "endAt": None, "tz": "UTC",
                    "stomach": None, "consumerName": None, "notes": "",
                    "isPlanned": True, "customUnitId": None,
                },
            ],
            "ratings": [{"id": uuid(0xA1), "at": 1764548100000, "option": "two_plus"}],
            "timedNotes": [{
                "id": uuid(0xB1), "at": 1764546300000, "text": "Felt warm 🌡",
                "colorArgb": 4294198070, "showInTimeline": True,
            }],
        }],
        "customSubstances": [{
            "id": uuid(0xC5), "name": "Saline", "units": "spray",
            "description": "Not a drug: a placeholder.",
        }],
        "customUnits": [{
            "id": uuid(0xC0), "substanceRef": uuid(0xC5), "name": "one spray", "unit": "spray",
            "dosePerUnit": None, "isEstimate": False, "archived": False,
            "createdAt": 1764540000000,
        }],
        "substanceColors": [
            {"substanceRef": "MDMA", "colorArgb": 4294940672},
            {"substanceRef": uuid(0xC5), "colorArgb": 0},
        ],
        "reminders": [
            {
                "id": uuid(0xD1), "kind": "hydration", "enabled": False,
                "schedule": {"everyMinutes": 60}, "params": {},
            },
            {
                "id": uuid(0xD2), "kind": "supplement", "enabled": True,
                "schedule": {"minuteOfDay": 540}, "params": {"label": "Magnesium"},
            },
            {
                "id": uuid(0xD3), "kind": "redose", "enabled": True,
                "schedule": {}, "params": {},
            },
            {
                "id": uuid(0xD4), "kind": "frequency", "enabled": False, "schedule": {},
                "params": {"substanceRef": uuid(0xC5), "uses": 3, "windowDays": 30},
            },
            {
                "id": uuid(0xD5), "kind": "planned", "enabled": True,
                "schedule": {}, "params": {},
            },
        ],
        "settings": {
            "journal.groupingWindowMinutes": 720,
            "privacy.hideSubstanceNames": True,
            "timeline.timeMode": "relative",
            "journal.view": "calendar",
            "appearance.themeMode": "dark",
            "appearance.language": "es",
            "dataset.updates.enabled": True,
        },
    }


def minimal():
    return {
        "formatVersion": 1, "exportedAt": 1765497600000, "appVersion": "0.1.0",
        "datasetVersion": "1.0.0", "experiences": [], "customSubstances": [],
        "customUnits": [], "substanceColors": [], "reminders": [], "settings": {},
    }


def text_of(document):
    return json.dumps(document, ensure_ascii=False, indent=2) + "\n"


VALID = [
    ("minimal", "an export of an empty journal", minimal,
     "docs/SPEC.md, Import and export: Zadrya JSON { formatVersion, exportedAt, appVersion, "
     "datasetVersion, experiences[], customSubstances[], customUnits[], substanceColors[], "
     "reminders[], settings{} }"),
    ("every-table", "every user table of schema v1 and every known setting", every_table,
     "docs/SPEC.md, Local data model; " + ADR_LAYOUT + ": the document mirrors the user tables"),
    ("boundaries", "the limits of every number", None,
     ADR_LAYOUT + ": instants within a Dart DateTime, colors 0xAARRGGBB, window 0 to 72 h"),
]


def boundaries():
    doc = every_table()
    ingestion = doc["experiences"][0]["ingestions"][0]
    ingestion.update({"dose": 0, "estimateDeviation": 0, "startAt": -8640000000000000,
                      "endAt": 8640000000000000})
    doc["experiences"][0]["timedNotes"][0]["colorArgb"] = 4294967295
    # An alpha of 0xFE: a color that Zadrya chose (ADR 0066).
    doc["substanceColors"][0]["colorArgb"] = 0xFEEE7BB5
    doc["settings"] = {"journal.groupingWindowMinutes": 0}
    doc["exportedAt"] = 8640000000000000
    return doc


def at(document, path):
    """The parent and key of a path such as experiences.0.ingestions.0.dose."""
    parts = [int(p) if p.isdigit() else p for p in path.split("|")]
    node = document
    for part in parts[:-1]:
        node = node[part]
    return node, parts[-1]


def change(path, value):
    def apply(document):
        parent, key = at(document, path)
        parent[key] = value
    return apply


def remove(path):
    def apply(document):
        parent, key = at(document, path)
        del parent[key]
    return apply


I = "experiences|0|ingestions|0|"
S = "$.experiences[0].ingestions[0]"
SCHEMA_SRC = "docs/export/zadrya-export-v1.schema.json"
INVALID = [
    ("newer-format-version", "a newer formatVersion", change("formatVersion", 2),
     "$.formatVersion", "const", ADR_LAYOUT + ": formatVersion 1"),
    ("missing-format-version", "no formatVersion", remove("formatVersion"),
     "$", "required", ADR_LAYOUT + ": every document names its formatVersion"),
    ("missing-settings", "no settings object", remove("settings"),
     "$", "required", "docs/SPEC.md, Import and export: settings{}"),
    ("unknown-top-level-key", "a key the format does not have", change("journal", []),
     "$", "additionalProperties", ADR_LAYOUT + ": unknown keys are refused"),
    ("app-version-not-semver", "an app version that is not x.y.z", change("appVersion", "1.0"),
     "$.appVersion", "pattern", SCHEMA_SRC + ": semver"),
    ("app-version-trailing-newline", "a version with a newline after it", change("appVersion", "0.1.0\n"),
     "$.appVersion", "pattern", SCHEMA_SRC + ": patterns end with $(?![\\s\\S])"),
    ("exported-at-iso-text", "an instant written as ISO 8601 text", change("exportedAt", "2025-12-12T00:00:00Z"),
     "$.exportedAt", "type", ADR_LAYOUT + ": instants are integer UTC milliseconds"),
    ("exported-at-beyond-datetime", "an instant past a Dart DateTime", change("exportedAt", 8640000000000001),
     "$.exportedAt", "maximum", SCHEMA_SRC + ": instants within the range of a Dart DateTime"),
    ("experience-id-uppercase", "an uppercase UUIDv7", change("experiences|0|id", uuid(0xE1).upper()),
     "$.experiences[0].id", "pattern", "docs/adr/0014-domain-layout-and-purity.md: canonical lowercase UUIDv7"),
    ("experience-id-uuid-v4", "a UUIDv4 identifier", change("experiences|0|id", "019ad2a0-0000-4000-8000-0000000000e1"),
     "$.experiences[0].id", "pattern", "schema v1: CHECK (... substr(id, 15, 1) = '7' ...)"),
    ("experience-missing-ingestions", "an experience without its ingestions list", remove("experiences|0|ingestions"),
     "$.experiences[0]", "required", ADR_LAYOUT + ": every field is required"),
    ("experience-favorite-as-number", "a favorite flag written as 1", change("experiences|0|isFavorite", 1),
     "$.experiences[0].isFavorite", "type", ADR_LAYOUT + ": booleans are JSON booleans"),
    ("ingestion-experience-id", "an ingestion that repeats its experience id",
     change(I + "experienceId", uuid(0xE1)),
     S, "additionalProperties", ADR_LAYOUT + ": an ingestion belongs to the experience it is nested in"),
    ("ingestion-negative-dose", "a negative dose", change(I + "dose", -1),
     S + ".dose", "minimum", "schema v1: CHECK (dose IS NULL OR dose >= 0)"),
    ("ingestion-dose-as-text", "a dose written as text", change(I + "dose", "100"),
     S + ".dose", "type", "schema v1: dose REAL"),
    ("ingestion-negative-deviation", "a negative deviation", change(I + "estimateDeviation", -0.5),
     S + ".estimateDeviation", "minimum", "schema v1: CHECK (estimate_deviation IS NULL OR estimate_deviation >= 0)"),
    ("ingestion-missing-dose", "an unknown dose left out instead of null", remove(I + "dose"),
     S, "required", ADR_LAYOUT + ": null is written out, never left out"),
    ("ingestion-end-as-text", "an end written as text", change(I + "endAt", "later"),
     S + ".endAt", "type", ADR_LAYOUT + ": instants are integer UTC milliseconds"),
    ("ingestion-fractional-start", "a start with a fraction of a millisecond", change(I + "startAt", 1764540900000.5),
     S + ".startAt", "type", "docs/adr/0014-domain-layout-and-purity.md: no part below a millisecond"),
    ("ingestion-empty-zone", "an empty zone", change(I + "tz", ""),
     S + ".tz", "pattern", "schema v1: CHECK (length(tz) > 0)"),
    ("ingestion-zone-with-space", "a zone that is not an IANA identifier", change(I + "tz", "Europe/Madrid "),
     S + ".tz", "pattern", "lib/core/domain/time_zone_id.dart: an IANA zone identifier"),
    ("ingestion-blank-substance", "a substance of spaces only", change(I + "substanceRef", "  "),
     S + ".substanceRef", "pattern", "docs/adr/0014-domain-layout-and-purity.md: an empty substance is refused"),
    ("ingestion-blank-route", "an empty route", change(I + "route", ""),
     S + ".route", "pattern", "docs/adr/0014-domain-layout-and-purity.md: an empty route is refused"),
    ("ingestion-blank-companion", "a companion name of spaces only", change(I + "consumerName", "   "),
     S + ".consumerName", "pattern", "docs/adr/0014-domain-layout-and-purity.md: no blank companion"),
    ("ingestion-companion-next-line", "a companion name of U+0085 only, blank for String.trim",
     change(I + "consumerName", "\u0085"),
     S + ".consumerName", "pattern", "docs/adr/0014-domain-layout-and-purity.md: no blank companion"),
    ("ingestion-blank-stomach", "an empty stomach fullness", change(I + "stomach", ""),
     S + ".stomach", "pattern", "docs/adr/0014-domain-layout-and-purity.md: no blank stomach"),
    ("ingestion-planned-missing", "an ingestion without the planned flag", remove(I + "isPlanned"),
     S, "required", "docs/SPEC.md, Local data model: is_planned INTEGER NOT NULL"),
    ("ingestion-custom-unit-not-uuid", "a custom unit id that is not a UUIDv7", change(I + "customUnitId", "pill"),
     S + ".customUnitId", "pattern", "schema v1: custom_unit.id is a UUIDv7"),
    ("rating-unknown-option", "a rating outside the Shulgin scale", change("experiences|0|ratings|0|option", "five_plus"),
     "$.experiences[0].ratings[0].option", "enum", "schema v1: CHECK (option IN ('minus', ..., 'four_plus'))"),
    ("timed-note-color-above-32-bits", "a color above 32 bits", change("experiences|0|timedNotes|0|colorArgb", 4294967296),
     "$.experiences[0].timedNotes[0].colorArgb", "maximum", "schema v1: CHECK (color_argb BETWEEN 0 AND 0xFFFFFFFF)"),
    ("custom-substance-blank-name", "a custom substance without a name", change("customSubstances|0|name", ""),
     "$.customSubstances[0].name", "pattern", "docs/adr/0026-journal-data-layer.md: custom substances need a name"),
    ("custom-unit-negative-dose", "a negative dose per unit", change("customUnits|0|dosePerUnit", -2),
     "$.customUnits[0].dosePerUnit", "minimum", "docs/adr/0026-journal-data-layer.md: a non-negative dose per unit"),
    ("substance-color-negative", "a negative color", change("substanceColors|0|colorArgb", -1),
     "$.substanceColors[0].colorArgb", "minimum", "schema v1: CHECK (color_argb BETWEEN 0 AND 0xFFFFFFFF)"),
    ("reminder-unknown-kind", "a reminder kind the schema does not close over", change("reminders|0|kind", "sleep"),
     "$.reminders[0].kind", "enum", "schema v1: CHECK (kind IN ('hydration', 'supplement', 'redose', 'frequency', 'planned'))"),
    ("reminder-schedule-as-text", "a schedule written as JSON text", change("reminders|0|schedule", "{}"),
     "$.reminders[0].schedule", "type", ADR_LAYOUT + ": schedule and params are JSON objects, not text"),
    ("reminder-unknown-schedule-key", "a schedule with a key no kind has", change("reminders|2|schedule|hour", 9),
     "$.reminders[2].schedule", "additionalProperties", ADR_LAYOUT + ": unknown keys are refused"),
    ("reminder-hydration-too-often", "a hydration reminder every 29 minutes",
     change("reminders|0|schedule|everyMinutes", 29),
     "$.reminders[0].schedule.everyMinutes", "minimum", ADR_REMINDERS + ": from 30 to 360 minutes"),
    ("reminder-time-after-midnight", "a supplement at 24:00", change("reminders|1|schedule|minuteOfDay", 1440),
     "$.reminders[1].schedule.minuteOfDay", "maximum", ADR_REMINDERS + ": minutes 0 to 1439"),
    ("reminder-threshold-zero", "a frequency alert for zero uses", change("reminders|3|params|uses", 0),
     "$.reminders[3].params.uses", "minimum", ADR_REMINDERS + ": 1 to 100 uses"),
    ("setting-unknown-key", "a setting the app does not know", change("settings|onboarding.completed", True),
     "$.settings", "additionalProperties", ADR_LAYOUT + ": only known preferences, never internal state"),
    ("setting-window-above-72-hours", "a grouping window above 72 h",
     change("settings|journal.groupingWindowMinutes", 4321),
     "$.settings['journal.groupingWindowMinutes']", "maximum", "docs/adr/0029-settings-screen.md: 0 to 72 h"),
    ("setting-unknown-language", "a language the app does not have", change("settings|appearance.language", "fr"),
     "$.settings['appearance.language']", "enum", "docs/SPEC.md, Non-functional requirements: English and Spanish"),
]


def append(path, value):
    def apply(document):
        parent, key = at(document, path)
        parent[key].append(value)
    return apply


def both(*mutations):
    def apply(document):
        for mutate in mutations:
            mutate(document)
    return apply


# Documents the schema accepts but the import refuses, each breaking one rule
# a JSON Schema cannot state (ADR 0040, The document): 'expect' is the refusal
# and 'path' where the reader finds it.
CROSS = ADR_LAYOUT + ", The document"
REFUSED = [
    ("duplicate-experience-id", "two experiences with one id",
     append("experiences", {
         "id": uuid(0xE1), "title": "", "locationText": "", "notes": "", "isFavorite": False,
         "createdAt": 1764540900000, "sortAt": 1764540900000,
         "ingestions": [], "ratings": [], "timedNotes": [],
     }),
     "duplicateId", "$.experiences[1].id", CROSS + ": every identifier is unique within its table"),
    ("duplicate-ingestion-id", "two ingestions with one id", change("experiences|0|ingestions|1|id", uuid(1)),
     "duplicateId", "$.experiences[0].ingestions[1].id",
     CROSS + ": every identifier is unique within its table"),
    ("duplicate-custom-substance-id", "two custom substances with one id",
     append("customSubstances", {"id": uuid(0xC5), "name": "Other", "units": "ml", "description": ""}),
     "duplicateId", "$.customSubstances[1].id", CROSS + ": every identifier is unique within its table"),
    ("unknown-custom-unit", "an ingestion counted in a custom unit the file does not have",
     change("experiences|0|ingestions|1|customUnitId", uuid(0xC1)),
     "unknownCustomUnit", "$.experiences[0].ingestions[1].customUnitId",
     CROSS + ": customUnitId names an exported custom unit"),
    ("unknown-custom-substance", "an ingestion of a custom substance the file does not have",
     change("experiences|0|ingestions|1|substanceRef", uuid(0xC6)),
     "unknownCustomSubstance", "$.experiences[0].ingestions[1].substanceRef",
     CROSS + ": a substanceRef shaped as a UUIDv7 names an exported custom substance"),
    ("unknown-custom-substance-of-unit", "a custom unit of a custom substance the file does not have",
     change("customUnits|0|substanceRef", uuid(0xC6)),
     "unknownCustomSubstance", "$.customUnits[0].substanceRef",
     CROSS + ": a substanceRef shaped as a UUIDv7 names an exported custom substance"),
    ("unknown-custom-substance-color", "a color of a custom substance the file does not have",
     change("substanceColors|1|substanceRef", uuid(0xC6)),
     "unknownCustomSubstance", "$.substanceColors[1].substanceRef",
     CROSS + ": a substanceRef shaped as a UUIDv7 names an exported custom substance"),
    ("duplicate-substance-color", "two colors for one substance",
     append("substanceColors", {"substanceRef": "MDMA", "colorArgb": 1}),
     "duplicateSubstanceColor", "$.substanceColors[2].substanceRef",
     CROSS + ": substanceColors has one entry per substanceRef"),
    ("ingestion-end-before-start", "an ingestion that ends before it starts",
     change("experiences|0|ingestions|1|endAt", 1764544499999),
     "invalidRecord", "$.experiences[0].ingestions[1]",
     CROSS + ": every record builds its journal value type (endAt not before startAt)"),
    ("ingestion-deviation-without-estimate", "a deviation without the estimate flag",
     change(I + "isEstimate", False),
     "invalidRecord", S, CROSS + ": every record builds its journal value type (a deviation only with an estimated dose)"),
    ("ingestion-deviation-without-dose", "a deviation of an unknown dose",
     change(I + "dose", None),
     "invalidRecord", S, CROSS + ": every record builds its journal value type (a deviation only with an estimated dose)"),
    ("ingestion-dataset-route-in-other-case", "a dataset route written in another case",
     change(I + "route", "Oral"),
     "invalidRecord", S, CROSS + ": every record builds its journal value type (the route rule)"),
    ("reminder-key-of-another-kind", "a hydration reminder with a time of day",
     change("reminders|0|schedule|minuteOfDay", 540),
     "invalidRecord", "$.reminders[0]", ADR_REMINDERS + ": a key of another kind is refused"),
    ("reminder-key-missing", "a supplement without its label", remove("reminders|1|params|label"),
     "invalidRecord", "$.reminders[1]", ADR_REMINDERS + ": every key is required"),
    ("unknown-custom-substance-of-reminder", "a frequency alert about a custom substance the file does not have",
     change("reminders|3|params|substanceRef", uuid(0xC6)),
     "unknownCustomSubstance", "$.reminders[3].params.substanceRef",
     CROSS + ": a substanceRef shaped as a UUIDv7 names an exported custom substance"),
]


def dart_path(parts):
    """A JSON path as the app's JsonSchema writes it."""
    out = "$"
    for part in parts:
        if isinstance(part, int):
            out += f"[{part}]"
        elif re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", part):
            out += "." + part
        else:
            out += f"['{part}']"
    return out


def samples():
    with open(SCHEMA, encoding="utf-8") as file:
        schema = json.load(file)
    validator = jsonschema.Draft202012Validator(
        schema, format_checker=jsonschema.Draft202012Validator.FORMAT_CHECKER)
    validator.check_schema(schema)
    builders = {"minimal": minimal, "every-table": every_table, "boundaries": boundaries}
    index = {"valid": [], "invalid": [], "refused": []}
    texts = {}
    for name, what, _, source in VALID:
        document = builders[name]()
        errors = list(validator.iter_errors(document))
        assert not errors, f"{name}: {[e.message for e in errors]}"
        texts[name] = text_of(document)
        write_json(f"samples/valid/{name}.json", document)
        index["valid"].append({"name": what, "file": f"valid/{name}.json", "source": source})
    for name, what, mutate, path, keyword, source in INVALID:
        document = every_table()
        mutate(document)
        errors = list(validator.iter_errors(document))
        found = sorted({(dart_path(e.absolute_path), e.validator) for e in errors})
        assert found == [(path, keyword)], f"{name}: expected {(path, keyword)}, got {found}"
        write_json(f"samples/invalid/{name}.json", document)
        index["invalid"].append({"name": what, "file": f"invalid/{name}.json",
                                 "path": path, "keyword": keyword, "source": source})
    for name, what, mutate, expect, path, source in REFUSED:
        document = every_table()
        mutate(document)
        errors = list(validator.iter_errors(document))
        assert not errors, f"{name}: {[e.message for e in errors]}"
        write_json(f"samples/refused/{name}.json", document)
        index["refused"].append({"name": what, "file": f"refused/{name}.json",
                                 "expect": expect, "path": path, "source": source})
    write_json("samples/samples.json", {
        "$comment": "Sample exports for docs/export/zadrya-export-v1.schema.json, written and checked by tool/backup-vectors.py with the jsonschema package. Each valid file passes. Each invalid file is valid/every-table.json with one change, and breaks exactly one rule: 'path' (as the app's JsonSchema writes it) and 'keyword' are the one violation expected. Each refused file is valid/every-table.json with one change that the schema accepts but a rule of ADR 0040 it cannot state refuses: 'expect' is the import's refusal (duplicateId, unknownCustomUnit, unknownCustomSubstance, duplicateSubstanceColor or invalidRecord) and 'path' the first place it is found, in document order.",
        "valid": index["valid"],
        "invalid": index["invalid"],
        "refused": index["refused"],
    })
    return texts


def main():
    if sys.version_info[:2] != (3, 12):
        sys.exit("run with uv run --python 3.12 (see the docstring)")
    argon2_vectors()
    gcm_vectors()
    texts = samples()
    container_vectors(texts)
    print(f"wrote {OUT}")


if __name__ == "__main__":
    main()
