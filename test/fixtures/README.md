# Test fixtures

Inputs the tests read from files, one directory per area:

- `dataset/`: the vendored schema fixtures of Zadrya/Data and the signature vectors (see its README);
- `onboarding/`: the UC-01 initialization cases;
- `journal/`: the journal value types;
- `substances/`: dose classification, mass units and the intensity curve.

## Reference cases for domain rules

Every rule of the domain (`lib/**/domain/**`) has at least one reference case here, written before the code it checks (docs/adr/0014-domain-layout-and-purity.md). Each slice adds its cases to the file of its area, or a new file next to it.

A case file is JSON with a `$comment` that names the code under test and explains the fields, and a list of cases. Each case has:

- `name`: what the case shows, in a few words; the test uses it in its own name;
- the input: the values the code receives, written out, or a `change` applied to a shared `base` when many cases differ in one field;
- the expected output: `expect`, the exact value or verdict, with the tolerance next to it when the result is a real number;
- `source`: where the expectation comes from, one of
  - a spec line: `docs/SPEC.md, <section>: <quoted words>`;
  - a schema constraint: `schema v1: <the CHECK>`;
  - an ADR: `docs/adr/<file>: <the decision>`;
  - a worked example: the calculation by hand in the case's `$comment`, or a published reference (an article, PsychonautWiki Journal v11.11 with the file and function), so a reviewer can redo it without the code.

A case that comes from a decision rather than the spec cites the ADR that made it. When a rule changes, change its cases and their source in the same commit as the code.

`test/fixtures/journal/value_types.json` shows the format.
