# 28. Guides

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-11)
- Date: 2026-12-11

## Context

The spec lists the Guides tab ("MVP functional scope"): "translated harm reduction content (researching a substance, drug checking and reagents, volumetric dosing, routes of administration, set and setting, emergency signs and when to seek help)". It also asks for complete English and Spanish with no strings in code ("Non-functional requirements", i18n) and an app that works offline ("Principles", 7). It does not say where the text comes from, how it is stored, how links behave or how it is credited.

PsychonautWiki Journal v11.11, the app's functional reference, has a "Safer use" tab with matching topics, written by Isaak Hanimann under GPL-3.0-or-later and partly taken from PsychonautWiki articles (CC BY-SA 4.0). The Settings slice builds the licenses and attributions screen later (Phase 7).

## Decision

### Content source

The guides adapt existing, attributed harm reduction text instead of writing new medical claims:

- PsychonautWiki Journal v11.11 (Isaak Hanimann, GPL-3.0-or-later), commit `73f013752cea2f05558c1ed091cdccd3dfcde62b`, the commit already credited in `NOTICE` and `DATA_LICENSES.md`: `ui/tabs/safer/SaferUseScreen.kt`, `ReagentTestingScreen.kt`, `VolumetricDosingScreen.kt`, `SaferHallucinogensScreen.kt` and `data/substances/AdministrationRoute.kt`.
- PsychonautWiki (CC BY-SA 4.0, per its [Copyrights](https://psychonautwiki.org/wiki/Copyrights) page), read on 2026-12-11: [Responsible drug use](https://psychonautwiki.org/wiki/Responsible_drug_use), [Substance overdose](https://psychonautwiki.org/wiki/Substance_overdose) and [Recovery position](https://psychonautwiki.org/wiki/Recovery_position).

Each spec topic is one guide, in the spec's order:

| Guide | Adapted from |
| --- | --- |
| Researching a substance | Journal "Safer use" 1, 3, 5, 7, 8, 9; PsychonautWiki, Responsible drug use (Dosage, Effects, Addiction) |
| Drug checking and reagents | Journal "Safer use" 2 and "Reagent testing"; PsychonautWiki, Responsible drug use (Reagent testing kits) |
| Volumetric dosing | Journal "Volumetric liquid dosing" |
| Routes of administration | Journal `AdministrationRoute` texts and "Safer use" 6 |
| Set and setting | Journal "Safer use" 4 and "Safer hallucinogens" |
| Emergency signs and when to seek help | PsychonautWiki, Substance overdose and Recovery position; Journal "Safer use" 10 |

### Adaptation

The text is shortened and reorganized, and nothing is added that the sources do not say. What was left out, and why:

- The "Aborting trips" section of "Safer hallucinogens", which presents benzodiazepines and antipsychotics as an "eject button": it suggests taking another substance without dosing guidance, the opposite of the conservative direction.
- The treatments of "Substance overdose" that give a medicine and a dose (repeated naloxone up to 10 mg, a benzodiazepine for a stimulant overdose). The emergency guide keeps only the signs, calling emergency services, telling them what was taken and when, the recovery position, and that opioid overdoses are treated with naloxone.
- The list of drug checking services by country and the reagent kit sellers of the Journal: the list dates from 2023 and cannot be kept current here, and a stale address or a store link is worse than none. The guide points to free and anonymous services in general.
- "All substances should dissolve in alcohol" (Journal, volumetric dosing): a general claim the source does not support. The guide keeps "many substances do not dissolve in water" and tells the reader to research the solvent.
- Anecdotal or historical detail (yopo rituals, snuff, cannabis transfer rates and breath holding), the transdermal route (medical patches only), the recovery position video and the Journal's "report a missing service" contact.

Signs in the emergency list are not narrowed ("confusion, delirium or psychosis", not "severe confusion"; "a very high or very low body temperature", from the stimulant, anticholinergic and alcohol sections): when in doubt, the guide errs towards calling for help. The advice for someone awake after drinking starts with "If they show any of the signs above, call emergency services now", so it never reads as "wait" after the list.

The Spanish text is a translation of the English adaptation, in neutral Spanish. Link labels say "(en inglés)" when the page is in English.

### Licensing

The guide files hold GPL-3.0-or-later text from the Journal and CC BY-SA 4.0 text from PsychonautWiki. Creative Commons lists GPLv3 (version 3, not "or later") as compatible with CC BY-SA 4.0 for adaptations. So:

- the parts adapted from the Journal are under GPL-3.0-or-later;
- the parts adapted from PsychonautWiki articles are under the terms of GPLv3 and CC BY-SA 4.0, without "or later", keeping the CC BY-SA 4.0 attribution and the notice of changes.

`REUSE.toml` annotates the files as `GPL-3.0-or-later AND CC-BY-SA-4.0` with both copyright holders, `DATA_LICENSES.md` records the sources, their terms and the changes, and `NOTICE` names the Journal files.

Every guide lists its sources, and the reader shows each one at the end, as CC BY-SA 4.0 section 3(a)(1) asks: its name, its creator ("PsychonautWiki contributors" or "Isaak Hanimann"), its address, its license and the address of the license text (`https://creativecommons.org/licenses/by-sa/4.0/`, `https://www.gnu.org/licenses/gpl-3.0.html`). A note above them says the guide is adapted (English) or adapted and translated (Spanish) by Zadrya contributors. The parser refuses a guide without sources, a source without a creator, and any license other than `GPL-3.0-or-later` and `CC-BY-SA-4.0`.

### Storage and format

The guides are assets, one JSON file per language (`assets/guides/guides_en.json`, `guides_es.json`), not ARB messages: they are long structured text, and ARB would need hundreds of keys with no structure. They ship with the app, are read from the bundle and are never downloaded, so they work offline.

A catalog is `{"language", "guides"}`; a guide is `{"id", "title", "summary", "blocks", "sources"}`; a block is an object with one key, its kind: `heading`, `paragraph`, `bullets` (a list whose order does not matter), `steps` (numbered, to follow in order) or `link` (`{"label", "url"}`); a source is `{"name", "creator", "url", "license"}`. The pure Dart parser (`lib/features/guides/domain/guide_catalog.dart`) fails closed: strict JSON, no unknown key or kind, no blank text or empty list, no text with leading or trailing spaces, control characters or bidirectional control characters (which could hide or reorder what the reader sees), unique ids made of lowercase words joined by hyphens, at least one block and one source per guide, a license from the allowed set, and every address `https` with a valid host name (dot-separated labels of letters, digits and inner hyphens), no spaces, no user information and the default port. A malformed file is an error screen, never a partial catalog.

`guideStructureMismatches` (`lib/features/guides/domain/guide_structure.dart`) compares two languages: the same ids in the same order and, per guide, the same block kinds, item counts, link addresses and sources (by address and license, in order); only the text differs, source names and creators included, so the Spanish file can translate them. A test runs it on the bundled files, so a guide or a step missing in one language fails CI.

The app language picks the file; a language without guides falls back to English.

The reader's top bar shows the guide's title (shortened if needed; the full title is the page's heading, which screen readers announce). The note on how links work sits after the last block and before the sources, since it applies to every link of the guide.

### Links

Each link is shown as a labeled, selectable address with two buttons:

- "Copy" puts the address on the clipboard.
- "Open in your browser" opens it the way the substance page opens its article (docs/adr/0025-catalog-search-and-substance-screens.md): first a notice that names the address and says the user leaves Zadrya, then `externalLinkOpenerProvider` (`url_launcher` in the external browser, never an in-app web view). Nothing opens without that tap and that confirmation. The browser makes the connection; the app sends nothing and gains no network permission. If the browser cannot be opened, or the opener throws, a localized message says so.

The parser already limits every address to `https` with a host, no user information and the default port, so nothing else can reach the opener. The guides reuse the substance page's notice title, buttons and failure message, with their own body text that does not name PsychonautWiki, and import the provider from `lib/core/platform/external_link.dart` (moved there from the substances feature, since both features use it) rather than duplicating it.

## Consequences

- Changing a guide means changing both files; CI fails when their structure differs. Changing a fact means citing a source for it in this ADR or a new one.
- The content follows PsychonautWiki as read on 2026-12-11; a later review can refresh it from the same pages.
- The emergency guide gives no phone number, because numbers depend on the country; the welcome notice already tells the user to call the local emergency number.
