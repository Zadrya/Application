# Dataset fixtures

Reference cases for `lib/features/dataset/domain/`, written before the code.

## `schema/`

The schema fixture documents of Zadrya/Data, copied untouched from `tests/fixtures/schema/` at commit `acd75df7a81c0aac8e11125013b01fab17ab0c9f` (GPL-3.0-or-later):

- `<schema>/valid/*.json`: documents the schema accepts;
- `<schema>/invalid/*.json`: documents that each break exactly one rule.

`schema/invalid-cases.json` names, for every invalid document, the JSON path of the violation and the schema keyword that rejects it. It is generated from `tests/schema_cases.py` of the same commit (`substances_invalid()` and `manifest_invalid()`, field `path` and `rule`), so the app's validator is held to the exact verdicts of the pipeline's `jsonschema`.

When the vendored schemas change, copy the fixtures of the same commit and regenerate the file.

## Signatures

`test/features/dataset/domain/signature_test.dart` uses the public test vectors of Zadrya/Data `tests/test_signing.py`: RFC 8032 section 7.1 (tests 1, 2, 3 and SHA(abc)), the signature of test 1 with a non-canonical S, the fixed signature file vector, and the fourteen encodings of the points of small order. They are public material only; no private key is committed, and the other tests generate throwaway keys in memory.
