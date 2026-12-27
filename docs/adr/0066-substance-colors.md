# 66. Substance colors

- Status: accepted (the grouping by class and giving up color blindness are the owner's decisions of 2026-12-26; the rest was decided under the owner's delegated autonomy, 2026-12-12)
- Date: 2026-12-26

## Context

docs/SPEC.md asks for a palette, a stable color per substance (`substance_color`) and the color in the logging form. The table, the export and the import have been there since the first version, but nothing in the app wrote a color, so every substance had the same blue dot in the calendar. ADR 0027 and ADR 0031 had left it for later.

The owner decided on 2026-12-26 that the colors are grouped by the class of the substance, and that they do not have to be told apart with color blindness: "it is not a critical feature". This replaces "colorblind-safe" and "12 to 16" in docs/SPEC.md (Visual identity).

Version 0.1.0 is on phones: schema v1 and export format 1 cannot change for this.

## Decision

### Families

`lib/core/domain/substance_colors.dart` has one family per psychoactive class of the dataset that is large enough, and a neutral one:

| Family | Class in the dataset | Hue |
| --- | --- | --- |
| opioid | Opioids | red |
| entactogen | Entactogen | pink |
| dissociative | Dissociatives | teal |
| cannabinoid | Cannabinoid | green |
| psychedelic | Psychedelic | violet |
| stimulant | Stimulants | gold |
| depressant | Depressant | blue |
| other | any other, none, a custom substance, a name that is not in the dataset | grey |

- **Precedence.** A substance with several classes gets the first family of the table, the more specific one: MDMA is an entactogen, not a stimulant; kratom an opioid; nicotine a stimulant.
- **No class is joined to another.** A hallucinogen alone, a nootropic or a deliriant is grey, so that a color never says a class the dataset does not.
- **No psychoactive class** (14 substances of the bundled dataset): cannabis goes by its chemical class, "Cannabinoid", and one with the category `depressant`, `benzodiazepine` or `barbiturate` is a depressant. Bromazolam in grey next to a blue alprazolam would look like another kind of drug. No other category counts: `psychedelic` for buspirone and `stimulant` for apomorphine are doubtful.

### Which shade

Each family has three shades, 24 colors in all. A substance gets the shade that the fewest stored substances have, whoever chose them, and the first one when several do. A fourth stimulant shares a shade with another one: the name is always next to the color.

A stored color stays: a later dataset that moves a substance to another class changes nothing.

### Two themes

A color has a value for each theme, and the one of the dark theme is stored. Only `substanceColorOn` (a dot or another fill, with a ring) and `substanceStrokeOn` (a line and its number, Lines below) turn a stored color into the one drawn. A color that is not in the palette (from a PsychonautWiki Journal file) is drawn as it is, opaque.

The fills of the dark theme reach 3:1 on every surface. Those of the light theme do not: with 3:1, gold is brown and the dark shades are almost black. The ring of `SubstanceDot`, in `outline`, reaches it on every surface of both themes, for every fill (`test/core/theme/contrast_test.dart`). A color drawn without that ring has a darker value on the light theme (Lines, below).

### Who gives the color

`SubstanceColorAssigner` follows the journal while the app is open and gives a color to every substance that has none, the first one taken first, in one transaction that reads again which are missing. So one place covers a first dose, an edit, the journals of version 0.1.0, and every import. It never writes over a color. A failure is silent: the dot is an empty ring, which says no class, until the next change or start. Without the dataset it writes nothing, because grey would stay, and it tries again once the dataset can be read.

The user changes it on the page of the substance or in the logging form, where it is stored with the dose. A substance that was never logged shows the color it would get now, and says that Zadrya chooses it. A custom substance has the same row on its own page (docs/adr/0067-own-substances.md). The color belongs to the substance, not to the dose: undoing the dose, or the edit, it was picked with leaves the color, and it can be changed again in the same places. The palette is shown by family, and any color can be chosen for any substance.

### Who chose it

An import has to know whether anybody chose a color. **A color that Zadrya chose is stored with the alpha 0xFE, and one that the user chose with 0xFF.** Only `SubstanceColor.argb`, `assignedArgb` and `isAssigned` know this. Nothing on a screen shows it: a color is drawn opaque, and the palette marks and names it alike.

- It needs no new column and no new field: `color_argb` and `colorArgb` are any 32-bit number in schema v1 and in export format 1 (docs/export/zadrya-export-v1.schema.json). Version 0.1.0 reads such a file too, and draws the color almost opaque.
- A file keeps it: a color that Zadrya chose is still one after an export and an import.
- Version 0.1.0 never wrote a color of its own, and PsychonautWiki Journal files have opaque ones. All of them count as chosen.
- `isAssigned` is only true for a color of the palette, so a foreign color with that alpha counts as chosen, which is the safe side: it is kept.
- When the user picks the very color that is there, it is stored with 0xFF, and from then on it is chosen.

The alternatives were a column, which needs a migration and a new export format for a detail, and a list in the settings, which a merge does not bring and which can disagree with the table.

### Import

A change to ADR 0041 (Colors, reminders and settings), for a substance that has a color on the device and in the file:

| Device | File | Result |
| --- | --- | --- |
| chosen | chosen, another | the device's, counted as a conflict, as before |
| chosen | Zadrya's | the device's, counted as already here |
| Zadrya's | chosen | the file's, counted as updated |
| Zadrya's | Zadrya's | the device's, counted as already here |

Colors that Zadrya chose are not compared when the import checks that the journal is still the one of the preview: they can arrive a moment after a dose is logged, and the plan can be written over them. A replace takes the colors of the file as they are, and the substances without one get theirs afterwards.

### Calendar

The dots and the day sheet use the color. Under the grid, a legend names the families of the dots in the month, with the shades that are used. It leaves out a substance whose color is not one of its own family: with a gold MDMA it would otherwise call gold "Stimulant" for it. It is not shown in the intensity mode, which has no dots.

### Lines

Added 2026-12-26 with the colors of the timeline.

- **A third value.** A line has no ring, so it has to reach 3:1 by itself, on the surface of the plot and inside the uncertainty band of its own curve, which is the same color at an opacity of 18 %. The values of the dark theme do. For the light theme each color has a darker one for lines, less bright than its dot. A color outside the palette moves towards the text color until it reaches 3:1.
- **Several curves of one substance** (another route, or a companion's doses). The first one, the user's own when there is one, has the stored color. Every other one gets the shade of the same family that the fewest curves of the timeline have. When the three shades run out they repeat, and a color outside the palette has no other shade. Two substances that share a shade keep it too: a substance looks the same everywhere.
- So the color never tells curves apart by itself: the number on the badge and the name in the legend do, and planned curves stay dashed. The number is black or white, whichever is easier to read, at 4.5:1 or more.
- **The now line** is in the text color, with its label. Its former teal would look like a dissociative. The iOS widget keeps the teal, next to its one gold curve.

### Outside the app

Widgets and the live display never get the color of a substance. They can be set to hide names (ADR 0052), and a color would then still tell the class of what was taken. Their curve has one color for everything, also with names shown, so that nothing depends on that setting. `test/features/surfaces/no_substance_colors_test.dart` checks that no code that feeds or draws them uses the palette or the stored colors.

## Consequences

- Color is never the only cue: the day sheet and the label of each day name the substances, and the palette names every color.
- With color blindness some families look alike (red and green, or violet and blue, for example). It is accepted.
- A change of the palette needs care: `SubstanceColor.of` knows a stored color by its value, so a value that shipped has to stay known.
- A color that Zadrya chose stays in the table when the last dose of its substance is deleted, and counts for the shade of the next one. Logging the substance again shows the same color.
