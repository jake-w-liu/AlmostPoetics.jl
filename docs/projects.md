# Manuscript projects

A project is a UTF-8 TOML file with paths relative to its own directory. The same project can run in Julia, a shell or a build job. It never executes code from the configuration. Use Julia 1.13 or later. Only SHA and TOML from the Julia standard library are needed.

## First run

From the root of this package, use the [example](../examples/workshop/project.toml). Choose a new result directory. Its parent must exist.

```sh
julia --startup-file=no --project=. bin/poetics.jl check examples/workshop/project.toml
julia --startup-file=no --project=. bin/poetics.jl run examples/workshop/project.toml result
julia --startup-file=no --project=. bin/poetics.jl verify examples/workshop/project.toml result
```

The example has three intervening phrases and six legal orders. The requested exchange puts a paper umbrella where rainwater had appeared. Inspect `edit.txt` and `order.tsv` together. Every edit is relative to the input manuscript. The source files stay unchanged.

- `check` runs the complete calculation in memory and prints the run record. It writes no result files.
- `run` stages a result beside a new output directory, then renames it into place. It refuses existing destinations. A normal failure removes the staging directory. A power loss or forced process termination can leave temporary files. Use a local filesystem.
- `verify` recomputes the expected files. It rejects extra, missing or changed files, symlinked results and changes to input bytes, Julia version or package version. This is a consistency check. It does not authenticate the author of a manuscript.
- A successful command exits with status 0. Input and calculation errors exit with 1 and usage errors with 2.

```julia
using AlmostPoetics
project = "examples/workshop/project.toml"
files = runproject(project)
print(files["returns.tsv"])
# Setting output writes a new directory.
mktempdir() do dir
    out = joinpath(dir, "result")
    runproject(project; output=out)
    @assert verifyproject(project, out)
end
```

## Configuration

| Key | Meaning |
|---|---|
| `format` | Integer 1. Unknown keys fail validation. |
| `language` | `english`, `mandarin`, `japanese` or `german`. |
| `manuscript` | One line per lyric, in reading order. Empty lines, Markdown headings and square-bracket section markers are skipped. Other lines lose surrounding whitespace. All indexes refer to these retained lines starting at 1. Use spaces inside lines. |
| `dictionary` | Required for English and for manual German. Optional overrides for German proposals and Japanese. Omit for Mandarin. |
| `provider` | Optional. Use `ipa-dict` for German or `unidic` for Japanese. |
| `overlay` | Optional CMU-style replacement dictionary in English, or a Mandarin TOML table mapping characters to arrays of numbered readings. |
| `preferred` | A table of spellings and default pronunciations. It narrows the available readings for both the pool and manuscript. Leave a word out if it changes pronunciation in the text. |
| `readings` | Tables indexed by manuscript line, then token. Choose a pronunciation by its one-based dictionary index or its exact string. |
| `labels` | `free` keeps block sizes. `count` also fixes each spoken unit count. `pattern` fixes lexical tones, stress including secondary stress, or each Japanese mora's kana. Defaults to `free`. |
| `edit` | Optional pair `[return_position, predecessor_source_position]`. The second index is the position of the desired lead-in in the original. |
| `brief` | TOML lyric constraints. With a manuscript, validate and write the score. With a pool, select drafts. |
| `melody` | Optional melody TSV for the brief. A repeated slot must keep the same words and pronunciation. |
| `pool` | Annotated candidate TSV. Requires a brief. Keep headings and section markers out of the text column so each draft line survives import. Either a pool or a manuscript is required. |
| `pool_readings` | Like `readings`, keyed by candidate ID and then token index. |
| `top`, `beam` | Number of drafts requested and beam width. Defaults are 3 and 128. Use positive integers with top at most beam, or `beam = "all"` for exhaustive search. A finite beam may prune a solution. |
| `budget` | Positive integer limiting attempts to extend a draft. Project files default to 250,000 attempts with `beam = "all"` and unlimited attempts with a finite beam. Exhaustion fails the run before publication. |

For example, a manuscript with two one-character lines containing 行 can specify different readings.

```toml
format = 1
language = "mandarin"
manuscript = "lines.txt"
readings.1.1 = "xing2"
readings.2.1 = "hang2"
```

The return analysis uses literal text identities, so both occurrences stay fixed. The input reader reports unresolved words and ambiguous token positions before exporting. A project with only a pool does not produce a manuscript analysis. When both are supplied the manuscript and ranked drafts are scored independently. Reordering the manuscript is an editorial operation. The optional score describes the original manuscript. To check an edit against notes, use it as the manuscript and adjust any position-specific readings.

Consult the [language guide](languages.md) and [Mandarin pronunciation guide](mandarin.md).

## Interpreting a result

- `scan.tsv` lists one row per retained manuscript line. Japanese counts morae. Other languages count syllables.
- `returns.tsv` has one row per return. The original is included in the option count. A zero minimum means no change is possible. Group zero identifies a fixed adjacent predecessor. For other groups look up the matching group in `blocks.tsv` and take the source column. This representation avoids a quadratic list for highly repetitive texts.
- `links.tsv` lists the longest normalized handoff between each adjacent pair that shares one. Chinese and Japanese use characters. English and German use words.
- `run.toml` records the inputs and generated contents by SHA-256, plus versions, language, and where applicable the decimal number of admissible orders. Keep the project, the package commit and the input files. The record does not contain private paths.
- For a brief with a pool, inspect the drafts, per-line analyses, score tables and summary together. An invalid manuscript prevents the whole run. Outputs are held in memory, so process one work at a time for large collections.

The package can test constraints and suggest alternatives within supplied material. Selecting imagery, editing spoken phrasing and evaluating a reader's response remain separate decisions.

## Ranking lyrics against a tune

The [English example](../examples/ranking/project.toml) starts with a written melody. Run it from the package root using a new output directory.

```sh
julia --startup-file=no --project=. bin/poetics.jl run examples/ranking/project.toml result
julia --startup-file=no --project=. bin/poetics.jl verify examples/ranking/project.toml result
```

Edit `notes.tsv` to change the tune, `words.txt` to change a reading, `brief.toml` to change the editorial targets and `pool.tsv` to change the lines. Each of three slots has two candidates. The return of slot 1 reuses its line. The held syllable in the opening consumes a second note. The example reaches all eight drafts in 14 attempts and saves three scores. Line repetition, required predecessors and rhyme can reduce the number of legal combinations in a different pool.

In `run.toml`, `search.attempts` counts extensions tried after the per-line checks, including rejected links. `search.completed` counts valid complete drafts reached before choosing the requested number. `search.pruned` tells you whether a finite beam width discarded any unfinished draft. When true, a better continuation may have been missed. A beam that discards only complete drafts when limiting the report needs no such warning. An output from an older checkout without these fields cannot pass byte verification with this checkout. Keep the source revision with the project.

For an exhaustive ranking in Julia use `r = draftsearch(brief, pool; beam=nothing, top=3, budget=250_000)`. Inspect `r.attempts`, `r.completed`, `r.pruned` and `r.paths`. `compose` returns the paths only. The Julia API defaults to no attempt limit. Exact search visits candidates by ID at each slot, breaking ties by traversal order. A finite beam visits retained prefixes by increasing loss, breaking ties stably. The rankings can therefore differ in the order of equal losses. The exact search keeps a working prefix and a bounded set of best drafts in addition to the input and per-line scores. Its time cost can still grow exponentially. Use [the search benchmark](../benchmark/search.jl) to measure both modes locally.

## Prepare readings

For a German project use `language = "german"` and `provider = "ipa-dict"`. For Japanese use `language = "japanese"` and `provider = "unidic"` after running `sh data/japanese/install.sh`. Both use local data. Add `format = 1` and `manuscript = "lines.txt"`. From the package directory, run

```sh
julia --project=. bin/poetics.jl propose project.toml review
```

The new directory holds an editable `dictionary.txt` and `proposals.tsv`. The report numbers manuscript lines before pool entries in their original order. Proposals include unknowns and precede the application of preferred and per-token choices. For Japanese, one unknown context withholds that segment from the dictionary even if the report lists a proposed reading elsewhere. An explicit dictionary takes precedence.

To freeze the pronunciations, remove `provider`, set `dictionary = "review/dictionary.txt"` and supply missing decisions. Multiple readings still require choices. Run `check` or `run` to validate the complete project. With a provider enabled, `run` and `verify` include the same two files and the provider identity.
