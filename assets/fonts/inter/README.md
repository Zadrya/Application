# Inter

The app's typeface (docs/SPEC.md, "Identity": Inter with tabular figures for
doses and times), bundled so that the app and the golden tests never depend on
a system font.

- Source: the official release
  [Inter 4.1](https://github.com/rsms/inter/releases/tag/v4.1),
  asset `Inter-4.1.zip` (33,707,794 bytes), font version 4.001
  (`git-9221beed3`).
- SHA-256 of `Inter-4.1.zip`:
  `9883fdd4a49d4fb66bd8177ba6625ef9a64aa45899767dde3d36aa425756b11e`. The
  release has no published digest, so the hash was checked against an
  independent record of the same asset, the Homebrew cask `font-inter` 4.1.
- Files: `extras/ttf/Inter-{Regular,Medium,SemiBold,Bold}.ttf` (the static
  weights 400, 500, 600 and 700, all with the `tnum` feature) and
  `LICENSE.txt`, copied unmodified. `SHA256SUMS` pins them, and `make test`
  checks them with `shasum --check`.
- License: SIL Open Font License 1.1 (`LICENSES/OFL-1.1.txt`, annotated in
  `REUSE.toml`), copyright 2016 The Inter Project Authors. `LICENSE.txt` is also
  bundled as an asset and shown on the app's license page, as the OFL asks.

To update: download the new release, verify its hash against a second source,
replace the files, and regenerate `SHA256SUMS` and the goldens.
