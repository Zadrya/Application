# 47. Export password strength meter

- Status: accepted (decided under the owner's delegated autonomy, 2026-12-11)
- Date: 2026-12-12

## Context

The spec asks for a "minimum password of 10 characters with a strength meter" on the export (docs/SPEC.md, Non-functional requirements; UC-11). ADR 0039 counts the minimum in runes as typed, with no normalization, trimming or case folding, and leaves the meter to the export screen. The spec does not say how the meter estimates strength, what its levels are, or whether it may block an export.

The usual estimator, zxcvbn, is not in the spec stack (`tool/dependencies.allowed`), and its Dart ports bundle dictionaries of several hundred kilobytes. The meter must work offline, like the rest of the app, and it must never tell someone that a weak password is strong: an export file can be copied anywhere, and its password is the only thing that protects the journal.

## Decision

The rule and the meter are pure Dart in `lib/features/backup/domain/password_strength.dart`, with no new dependency.

### The minimum blocks, the meter advises

- `passwordMeetsMinimum` is the only check that blocks an export: at least 10 runes as typed (ADR 0039).
- `estimatePasswordStrength` returns a level, never a score or a percentage. The export screen (UC-11) shows it as advice and lets the user export at any level once the minimum is met. A meter that blocked would push people to add the predictable padding it penalizes ("Password1!").
- Below the minimum the level is always `tooShort`, whatever the variety of the characters.

### Levels and thresholds

The estimate is log2 of the guesses an attacker needs, in bits:

| Level | Estimate |
| --- | --- |
| `tooShort` | fewer than 10 runes |
| `weak` | under 40 bits |
| `fair` | 40 to under 60 bits |
| `strong` | 60 to under 80 bits |
| `veryStrong` | 80 bits or more |

The estimate is compared with the thresholds after rounding to 15 significant digits. The thresholds ignore the slowness of Argon2id (ADR 0039) on purpose: a level does not become wrong if an attacker's hardware gets faster.

### The estimate

The password is cut into pieces; each piece costs the cheapest reading that fits it, and the estimate is the cheapest cut of the whole password (a dynamic program over its runes). The readings, in bits:

- **A character:** log2 of the pool of the classes the whole password uses: lower case 26, upper case 26, digits 10, ASCII symbols and space 33, characters with no case outside ASCII (emoji, CJK, Arabic) 33. Letters outside ASCII ("ñ", Cyrillic, Greek) count as letters of their case and add nothing to the pool. A combining mark, a variation selector, a joiner or a skin tone modifier costs 1 bit and adds nothing: it follows the character before it.
- **A run of one character** (3 or more, case folded): the character plus log2 of the length.
- **A sequence, keyboard walk or numpad line** (3 or more, case folded, forwards or backwards): 6 bits plus log2 of the length. Sequences step the code point by one (`abc`, `987`); walks are rows and columns of QWERTY, AZERTY, QWERTZ, the Spanish row with "ñ" and the Russian ЙЦУКЕН rows, plus the digit and shifted digit rows, the digit and letter columns shifted or not (`1qaz`, `!qaz`) and the digits alternating with the row below (`1q2w`); numpad lines are rows, columns or diagonals of the numpad (7 8 9 over 4 5 6 over 1 2 3 over 0) in either direction, such as `147`, `7410` or `159`, which also covers a phone keypad, the same grid upside down. A snake such as `147852369` is cut into its lines.
- **A year** from 1900 to 2099: log2(200). **A date** of 6 or 8 digits, or three groups with one separator, in day-month-year, month-day-year or year-month-day order: log2(36600).
- **A common word**: log2 of its rank plus one, plus 1 bit for upper case or a capital first letter (log2 of the length plus 1 for any other mix of case), plus 1 bit for leetspeak, plus 1 bit when it is read backwards. Leetspeak is folded two ways (`1` as `i` or `l`, `|` as `i` or `l`, `9` as `g` or `q`). The list (`common_passwords.dart`) is hand-written for Zadrya, copies no published list, and has under 200 entries: passwords that every public study of leaks ranks near the top, in English and Spanish, a few Russian ones, and words of the app's context (its name, the export, drug slang).
- **A word-like run of letters**: 4 or more letters, all lower case, all upper case or with only a capital first letter, after folding leetspeak that stands for fewer letters than it leaves, costs 2 bits a letter, plus 1 bit for the case and 1 bit for leetspeak.
- **A separator** (space, `-`, `_`, `.`, `,`, `/`, `+`, `:`, `;`): 2 bits.
- **A character and its partner** (2 runes, in either order): the character followed by itself in the other case (`aA`) or by the other character of its key on a US keyboard (`1!`, `/?`): the character plus 1 bit.
- **Characters spaced by one separator unit** (3 or more characters, the same unit of 1 or 2 separators between every two of them, `p.a.s.s`, `p..a..s`, `p. a. s`): the estimate of the characters alone, plus 2 bits for each separator of the unit, plus 1 bit.
- **A run of partner pairs** (2 or more consecutive pairs, `Qq1!Ww2@`): the estimate of the first character of each pair, read as the halves of a deal are (dealt, but not as word-like runs), plus 1 bit. Like every other reading, it is found anywhere in the password, so a word in front (`Summer!Qq1!Ww2@`) does not hide it, unless the word's last letter joins the run (Known limits).
- **A repeated unit** of 2 or more runes repeated 2 or more times: the unit's own estimate plus log2 of the number of repeats.

A spaced stretch or a run of pairs is read from where it starts: the cut of its characters is computed once, every shorter piece of it reads its prefix from that cut, and only the whole stretch is also dealt. A piece that starts inside a stretch is not read as one, to keep the estimate fast; the piece from the stretch's start nearly always reads it at least as cheaply, and the exception is under Known limits.

The whole password is also **dealt into alternate blocks** of 1, 2 or 3 characters: the first, third and fifth blocks make one half, the second, fourth and sixth the other. Each half is estimated on its own (with the pool of the whole password) and 1 bit is added for the deal; the estimate is the cheaper of the cut and the deals. The halves are dealt again once, one character at a time, so `Aa1!Bb2@Cc3#` reads as `AaBbCc` (`ABC` and `abc`) and `1!2@3#` (`123` and `!@#`). The whole password, and only the whole password, is also dealt three ways one character at a time (`Qq1Ww2Ee3` reads as `QWE`, `qwe` and `123`), each third estimated like a half, plus log2(3) bits for the deal. The halves and thirds of a deal are not read as word-like runs: dealing breaks words apart, and a half of random characters is often in one case, which that reading would rate at 2 bits a letter.

A lone surrogate (half of a UTF-16 pair with no partner, which only a pasted string can hold) counts as U+FFFD before any reading: UTF-8 encodes every lone surrogate as the bytes of U+FFFD, and the key is derived from those bytes (ADR 0039), so different lone surrogates give the same key and are one character to an attacker. The minimum still counts them as the runes typed.

Only the first 64 runes are credited; the rest earns nothing, which keeps the estimate fast enough to run on every keystroke.

### Why the estimate is conservative

- The cheapest cut is never more than any one reading, so a pattern the rules know always lowers the estimate and never raises it.
- A word-like run costs 2 bits a letter whether or not it is a real word. That is about the information of English text per letter and a little less than a random word from a diceware list (12.9 bits for about 5 letters), so an unknown word, or a passphrase of words the list does not hold, is not credited as random letters. The price is that random lower case letters, which really are worth 4.7 bits each, are understated: 10 of them are `weak`. A generated password of mixed classes is understated too, though less: a stretch of 4 or more of its letters that happen to share a case, with digits folded as leetspeak, still reads as a word. Few random passwords of 16 characters get the full credit of their pool, and some made of letters and digits only are `fair`, rarely even `weak` (`Xba6oGxk2cDIYAEI`).
- Letters outside ASCII get no larger pool than their ASCII case, and characters with no case get 33, as if they were symbols, even though a script has many more: nothing in the estimate depends on Unicode tables that the stack does not provide.
- The levels ask for 60 bits for `strong` and 80 bits for `veryStrong`: what a passphrase gets depends on the length of its words, at 2 bits a letter and 2 bits a space. Five words averaging 6 letters are `strong` (68 bits) and six are `veryStrong` (82 bits); with 5 letters a word, about the diceware average, five words are `fair` (58 bits) and six are `strong` (70 bits), although by their number of possible choices they are worth about 64 and 77 bits. No text of the app may promise a level for a number of words.

### Known limits

- The readings find only the patterns they know. A password built from the user's own details (a name, a pet, a birthday written another way), a word in a language the list does not cover, or a keyboard layout not listed (Dvorak, Colemak, national layouts other than those named) is credited as if its characters were chosen at random within the rules above, so the meter can still overrate it. That is one reason it is advice: the 10-rune minimum and Argon2id hold whatever the meter says.
- Dealing into alternate blocks is tried on the whole password, its halves, and the whole of a spaced stretch or a run of pairs, not on any other part of it. Dealing three ways is tried on the whole password only, and four or more ways not at all. A run of pairs is found anywhere, but another interleaving that fills only part of a longer password (`Monkey` followed by `Ab12Cd34Ef56`) is read piece by piece, which credits it more. Spaced characters accept a unit of 1 or 2 separators, not longer ones or units that change along the password.
- A run of pairs is read only while every pair is in the same order. A run that switches order partway (`Qq1!W2@wEe3#rR4$`, 62.1 bits) is read in pieces and can rate strong. This is accepted: the shape is contrived, and the meter is advice, since only the 10-rune minimum blocks an export.
- A spaced stretch or a run of pairs is read only from its first character. When that character is also the last letter of a word in front (`password.1.2.3.4.5`, `passwordDqQwWeErR`), starting there breaks the word and starting after it is not tried, so the password is credited more than its parts are worth: `K7#xpassword.d.r.a.g.o.n` is `fair` where reading from the next character would make it `weak`. This is accepted to keep the estimate fast.
- The word list is small on purpose (under 200 entries). A common password that is not on it is read by the other rules: as a word-like run if it is letters, otherwise character by character.
- Only the first 64 runes are credited, and everything from 80 bits up is the same `veryStrong`.
- The estimate is a sum of costs, not a count of the guesses a real cracking tool would make in its order: it ranks passwords and promises no cracking time, and the meter shows none.
- The meter rates the password as typed. It cannot tell that the same visible password may later be typed with another Unicode spelling (NFC or NFD), which gives another key (ADR 0039), nor that lone surrogates collapse into U+FFFD in the key: it only rates them as such.

### On the device only

The estimate runs on the device, on the password as typed, and nothing about the password or its level is stored, logged or sent anywhere: the export has no network access (docs/SPEC.md, Privacy) and the meter needs none.

## Consequences

- The cases are in `test/fixtures/backup/password_strength.json`: the 9 and 10 rune boundary, emoji and joiners, NFC against NFD spellings, common passwords padded to 10 runes, keyboard walks, dates, random passwords and passphrases, and the thresholds; `test/features/backup/domain/password_strength_test.dart` checks them with hand calculations for a few exact estimates.
- The meter understates some good passwords (random lower case letters, random passwords of mixed classes with stretches in one case, passphrases of short words). That is accepted: it is advice, and erring low only asks for a longer password.
- The export screen (UC-11) shows the level with text, not color alone, and explains that the minimum blocks and the meter does not; its strings go through the ARB files in that slice.
- Changing a threshold, a reading or the list changes the cases and this ADR in the same pull request.
