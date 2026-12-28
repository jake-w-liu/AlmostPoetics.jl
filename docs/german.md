# Reading German verse

`germanlexicon` supplies 737,090 readings for 686,779 spellings. Julia reads
the checked-in [German Wiktionary derivative](../data/german/LICENSE.md)
offline. For a poem, pass the text as one string or give a set of tokens.
Omit `words` to load the whole dictionary. Each call checks the file and
creates an independent lexicon. Reuse one lexicon across the lines of a work.

## A rhyme in early Rilke

Lines 1 and 4 of Rainer Maria Rilke's
[*Im alten Hause*](https://de.wikisource.org/wiki/Im_alten_Hause?oldid=3779906)
share an ending despite the different spellings of their final words.

```julia
using AlmostPoetics
a = "Im alten Hause; vor mir frei"
b = "mit lautlos leisem Schritt vorbei."
de = germanlexicon(words=unique(vcat(tokenize(a), tokenize(b))))
sa, sb = scanline(de, a), scanline(de, b)
@assert sa.count == sb.count == 8
@assert sa.rime == sb.rime == ["aɪ̯"]
@assert rhymekind(sa, sb) == :perfect
```

## Review a decision

A token can have several stress patterns. In `umfahren`, choosing a
reading changes both the stress and the rhyme key. Pick by transcription
when recording a decision. A reader can also call `prefer!` once if a word
has the same reading throughout a particular text.

```julia
d = germanlexicon(words="umfahren")
@assert readings(d, "umfahren") == ["ʊm0 faː1 ʁən0", "ʊm1 faː2 ʁən0"]
@assert ismissing(scanline(d, "umfahren").count)
s = scanline(d, "umfahren"; choices=Dict(1 => "ʊm0 faː1 ʁən0"))
@assert s.rime == ["aːʁən"]
```

Historical spellings such as `daß`, poetic contractions and new compounds
can have no entries. `scanline` lists missing spellings in `unknown` and
unresolved alternatives in `variants`. Either condition leaves the count
missing, even when the alternatives agree on the number of syllables.

For a reading where the article carries no accent, supply a reviewed line.
An overlay adds or replaces the complete set of readings for each spelling,
including entries outside the filter. An overlay can be a local file path
or an IO stream. Use `german(io)` to rely entirely on your own transcriptions.

```julia
d = germanlexicon(words="Das Fenster", overlay=IOBuffer("Das das0 | as"))
@assert [u.stress for u in scanline(d,"Das Fenster").units] == [0,1,0]
```

## What the data mean

* The builder starts from 787,104 source rows. It keeps single spellings in
  the German alphabet with optional internal apostrophes, skips multi-letter
  all-capitals, lowercases keys, and deduplicates readings in source order.
  Capitalization and sense distinctions can merge. Check which reading the
  passage supports. Hyphens split tokens. Use precomposed umlauts.
* A vowel supplies a nucleus unless marked nonsyllabic. Explicit syllabic
  consonants also count, as in `Regen`. Each reading requires one primary
  stress. Unmarked monosyllables take stress 1 in isolation. Stress 0 means
  unstressed and 2 means secondary. Lexical stresses alone cannot establish
  the metre or a singer's emphasis.
* The builder skips unsupported transcriptions, including multisyllables
  without a primary stress. It keeps parseable variants of the same word.
  A single retained option does not rule out other readings in a source.
* IPA stress marks give boundaries. Elsewhere, an onset rule estimates the
  division between nuclei. Review junctures in compounds, loans and elisions.
  The exact rhyme key runs from the primary stressed nucleus through the
  word ending. Regional variants, reduction and historical pronunciation can
  change this comparison. No modernizations are inserted automatically.

## Rebuild or audit

Only rebuilding needs Python (standard library). From the
repository root, run the conversion checks and reconstruct the table in
a temporary directory.

```sh
python3 -B data/german/test_build.py
scratch=$(mktemp -d)
python3 data/german/build.py --download --output "$scratch/dictionary.tsv"
cmp data/german/dictionary.tsv "$scratch/dictionary.tsv"
```

The [builder](../data/german/build.py) pins a Git revision and a SHA-256
digest for [the upstream table](https://raw.githubusercontent.com/open-dict-data/ipa-dict/972cd67dd5f96bc5660e28070cde26e3928abcd7/data/de.txt).
A rebuild excludes 89,902 rows on spelling and rejects 1,918 individual
transcriptions among the retained rows. Replace `--download` with a local path to the pinned
`de.txt` for an offline rebuild. The default output is the bundled table.
The [Julia loader](../src/GermanData.jl) checks the derived file's digest
before parsing any rows. Keep [the attribution](../data/german/LICENSE.md)
with the data when redistributing it.
