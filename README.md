# AlmostPoetics.jl

Write and compare poems and lyrics in English, Mandarin, Japanese and German, with or without a melody. [Language choices](docs/languages.md) explains where to provide pronunciations. Japanese counts morae. Use [German lexical readings](docs/german.md) offline or the [optional Japanese reader](docs/japanese.md) with editable overrides. AlmostPoetics supports Julia 1.x from 1.13 onward and the SHA and TOML standard libraries.

## Installation

Install from the public repository in the Julia environment where you plan to use the package.

```julia
using Pkg
Pkg.add(url="https://github.com/jake-w-liu/AlmostPoetics.jl.git")
using AlmostPoetics
```

To run the examples and tests with their relative paths, start from a checkout of the repository. Run the tests with the current stable Julia release.

```sh
julia --startup-file=no --project=. -e 'using Pkg; Pkg.test()'
```

## Can a line move without losing its rhyme?

Run `julia --project=. examples/linked.jl` to compare two English readings. A single exchange before a repeated line costs two changed positions. Its rhyme partner must also move, bringing the cost to four. Use `linkassignment(plan, links, requests)` to check several choices at once. See [joint edits](docs/returns.md#joint-edits) for exact counts, alternatives and search limits.

## Check a manuscript

From the package root, validate the [Traditional Chinese project](examples/workshop/project.toml) in memory.

```sh
julia --startup-file=no --project=. bin/poetics.jl check examples/workshop/project.toml
```

The [project guide](docs/projects.md) describes how to save a result, verify every exported file, provide different readings for the same word, score a manuscript against a melody, and rank drafts. In Julia, use `runproject(path)`, `runproject(path; output=directory)` and `verifyproject(path, directory)`.

[Package metadata](Project.toml) · [Tests](test/runtests.jl)

## 中文現代詩 · Modern Chinese poetry

Run [門後](examples/mandarin.jl) offline. The example changes one character between two drafts and compares the images before and after a line returns.

```sh
julia --startup-file=no --project=. examples/mandarin.jl
```

```julia
using AlmostPoetics
d = mandarin()
s = scanline(d, "我替你關燈。")
s.count                    # 5
[u.tone for u in s.units]  # [3, 4, 3, 1, 1]
readings(d, "重")          # ["zhong4", "chong2"]
scanline(d, "重来"; choices=Dict(1=>"chong2")).count  # 2
```

简体字和繁體字都可以直接输入。多音字要按语境选读音。例子里，门后的铅笔线先让人想到身高。试着把「高」换成「大」，再读一遍「我替你關燈」。

Use the [Mandarin guide](docs/mandarin.md) for pronunciation, line lengths, rhyme and melody. The [research note](docs/returns.md) shows what the example measures and proposes a reader study.

## Compose before writing words

Run the [short example](examples/compose.jl) in a fresh output directory. To work on your own tune, pass a TOML plan as the script’s only argument.

```sh
out=$(mktemp -d)
julia --startup-file=no --project=. examples/compose.jl > "$out/melody.tsv" 2> "$out/harmony.tsv"
```

In Julia, call `result = buildmelody(TOML.parsefile(path))`. Audition the pitches and rests in `result.tsv` first. Check each note against the bar and chord in `result.report`. Once a tune works, use `readbrief(config; melody=result.melody)` to derive the syllable and stress constraints. Keep the score when you change the words.

| Field | Meaning |
|---|---|
| `tonic`, `range` | MIDI pitch of scale degree 1 and inclusive low and high MIDI limits. The scale is major. |
| `chords` | One diatonic triad root per 4/4 bar, as scale degrees 1 through 7. |
| `phrases` | Name a `figure`, a one-based `bar` and a lyric `slot` at each entrance. A repeated figure keeps its pitches and rhythm. A repeated slot keeps its words. Repeat at least one figure. |
| `lengths`, `pickup` | Give each figure 3–16 notes of 1–32 eighths each. An optional pickup starts 0–7 eighths before the bar. Include the preceding chord. Leave at least one eighth between phrases. |
| `contour`, `anchors` | Use one of `+`, `-`, `=` or `?` for each successive move. Optionally pin one-based note numbers to scale degrees. Degree 0 is the leading tone below 1. Degree 8 is the tonic above. |
| `stress` | One character per note. Use `1`, `0`, `?` or `-` as described below. Defaults to open stress. |
| `cadence` | Default `open`. A `half` ending lands on V on beat one or three. A `tonic` ending moves by step from degree 2 or 7 on V to degree 1 on the downbeat of I. If you hold the approach note across bars, use V at its attack and in the bar just before I. End the last phrase with this cadence. |
| `take` | One-based local rank, default 1. Inspect `result.figures[name]` for the selected degrees, rank and number of available choices. |

### What the profile enforces

Each note must fit every triad it spans across all occurrences. The only exception is an offbeat eighth between two stable notes. Approach and leave it by step as a [passing tone](https://musictheory.pugetsound.edu/mt21c/PassingTones.html) or a [neighbor](https://musictheory.pugetsound.edu/mt21c/NeighborTones.html). Each figure needs at least three different pitches. A pitch may repeat once in succession. The largest move is a perfect fourth. Inside a figure, a fourth must reverse by step immediately. Between phrases only the interval limit applies.

These are choices for a particular kind of singing. Try a different contour or rhythm to change the idea. For more on reusing a motif and varying its answer, see [Berklee’s melody lesson](https://online.berklee.edu/takenote/simple-tools-for-better-melodies/) and [period form](https://musictheory.pugetsound.edu/mt21c/PeriodForm.html).

The [search](src/Composition.jl) ranks candidates by adding two for a repeated pitch, one for an ornament, and the square of the number of skipped degrees for each move. Ties favor lower degrees first. The default budget is 250,000 visited prefixes per figure. If it runs out, narrow the range, anchor a note or raise `budget`. The search ranks figures independently. An incompatible join raises an error so you can choose another take. A passing score still needs a listener.

## Fit words to an existing melody

Run the [self-contained example](examples/fit.jl) from the package directory.

```sh
julia --startup-file=no --project=. examples/fit.jl
```

The opening phrase has three notes but only two syllables. The second syllable continues onto the third note. The example keeps “The tide” and “The rain”, rejects “The water”, and prints a note table with the opening words repeated at the end.

1. Write the tune in a tab-separated file. Use the header below. Beats and durations are in quarter notes. Negative starts allow pickups. Leave gaps for rests.
2. Give each performed phrase a consecutive number starting at 1. Assign a new slot to each new lyric line in order. Reuse its slot for a repeated line. The tune on the repeat may change.
3. Number syllables from 1 in each phrase. Use `0` for weak, `1` for stressed and `?` for either. Both primary and secondary English stress count as stressed. For another note on the same syllable, repeat its number and write `-`. A hold cannot cross a rest. All occurrences of a slot must agree on syllable count and have compatible stresses.

```tsv
phrase	slot	beat	duration	midi	syllable	stress
1	1	-0.5	0.5	60	1	0
1	1	0	1.5	65	2	1
1	1	1.5	1.0	64	2	-
```

Pass `melody = readmelody("melody.tsv")` to `readbrief(config; melody)`. Give the brief one scheme character per distinct lyric slot. Use `variations(brief, dict, grammar)` to expand the writer’s word lists and templates. Use `scorecard(stdout, brief, scans)` to check the selected lines and print the original pitches, beats and durations. The export marks continued syllables with `attack = 0`.

Try [the complete English project](examples/ranking/project.toml) to rank eight lyric drafts against one tune. [The project guide](docs/projects.md#ranking-lyrics-against-a-tune) shows how to set a work limit, compare exhaustive search with beam search and tell whether the search discarded any partial drafts.

For an annotated candidate table, `review(config, pool; melody)` ranks drafts before a manuscript exists. Add scans as a third positional argument to check a chosen manuscript. Supply either the distinct lines in slot order or all performed lines with their repeats. The ranking uses writer-supplied annotations. It cannot assess the sound of a tune.

### When only the syllable counts are known

Set `line_syllables = [5, 7, 5]` for three distinct lines. Optionally add `stress = ["??1?1", "", "??1?1"]`. An empty template leaves stress open. The scorecard lists syllables without assigning new notes. The older `syllables = [5, 7]` still means an inclusive range for every line. Any supplied range, exact counts and melody must agree. A range-only English or German manuscript may include extra repetitions when every stress template is empty. With positional stress templates, supply one line per slot or give the repeat order in the melody.

## Writing and checking

- [English](src/English.jl) reads CMU-style pronunciations. [Mandarin](src/Mandarin.jl) loads numbered pinyin. The [shared scanner](src/Pronunciation.jl) keeps unknown words and unresolved readings visible. Use `prefer!` for a default or choose a reading per token.
- [Sequence](src/Sequence.jl) ranks combinations of authored lines under a brief. The jump between two images is cosine distance between annotations supplied by the writer. An independent mood vector can keep the emotion steady as the images change.
- [Workshop](src/Workshop.jl) expands a local grammar and finds repeated lines. [Review](src/Review.jl) checks manuscripts, compares settings and prints drafts and annotations. [Score](src/Score.jl) aligns sung syllables to note accents.
- [Trace](src/Trace.jl) checks the links a writer wants to preserve and finds a recurring pitch and rhythm pattern in a vocal score. It does not judge emotional effect or infer poetic intent.

## A leap and its return

`imagetrace(songs, table)` accepts a dictionary whose keys are song IDs and whose values are vectors of lyric lines. Pass an IO or a path for the table. The header fields are `from_song`, `from_line`, `from_image`, `to_song`, `to_line`, `to_image` and `connection`, separated by tabs.

Use one-based sung line numbers from `readlyrics`. Include repeated lines. Exclude blank lines, headings and section labels. Quote a continuous phrase from each end. Matching ignores case and punctuation between words. Write down what connects the two images, then leave that explanation out of the lyric.

The result labels adjacent lines as `turn`, a later line as `return`, and two songs as `across`. Bad line numbers, stale phrases, duplicate connections, missing explanations and backward links within a song fail with a row number. A change elsewhere in a line can still change its meaning. Read the revised passage aloud.

## What repeated in the tune?

`motifmatches(notes, beats, span; tolerance=1/8)` takes MIDI pitches, strictly increasing onset positions in quarter-note beats and a one-based source range. Each result is a starting position, including the source. Pitches must match exactly. Each onset is measured from its own phrase start. At 108 BPM the default allowance is about 69 ms.

For strict comparisons of triplets, pass integer or rational beats such as `[0, 1//3, 4, 4+1//3]` and set `tolerance=0`. Floating-point beats use `Float64` arithmetic, so leave a small tolerance for rounding when you read decimal positions.

Choose syllable attacks to compare words or every note to include written turns. The function checks one melodic line. It ignores timbre, loudness, durations and pitch bends. A high count alone tells you little about how memorable the song is.

## What can change before a refrain?

Run `julia --project=. examples/returns.jl`. The [return analysis](src/Returns.jl) preserves every ordered pair count, every repeated line at its written positions and any positional labels. The [guide](docs/languages.md) shows how to protect prosody and use German and Japanese readings. The [short Mandarin example](examples/mandarin.jl) also demonstrates a less restrictive comparison that preserves only symmetric distances when an entire cycle is reversed.

## License

The [MIT license](LICENSE) covers the code. The bundled Mandarin readings carry the [Unicode license](data/UNICODE-LICENSE.md). The [German pronunciation data](data/german/LICENSE.md) have their own attribution and CC BY-SA 4.0 terms. The [optional Japanese reader](docs/japanese.md) installs its dictionary separately.
