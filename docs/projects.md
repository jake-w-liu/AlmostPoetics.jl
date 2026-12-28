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
| `dictionary` | Required for English and German. Optional Japanese readings. Omit for Mandarin. |
| `overlay` | Optional CMU-style replacement dictionary in English, or a Mandarin TOML table mapping characters to arrays of numbered readings. |
| `preferred` | A table of spellings and default pronunciations. It narrows the available readings for both the pool and manuscript. Leave a word out if it changes pronunciation in the text. |
| `readings` | Tables indexed by manuscript line, then token. Choose a pronunciation by its one-based dictionary index or its exact string. |
| `labels` | `free` keeps block sizes. `count` also fixes each spoken unit count. `pattern` fixes lexical tones, stress including secondary stress, or each Japanese mora's kana. Defaults to `free`. |
| `edit` | Optional pair `[return_position, predecessor_source_position]`. The second index is the position of the desired lead-in in the original. |
| `brief` | TOML lyric constraints. With a manuscript, validate and write the score. With a pool, select drafts. |
| `melody` | Optional melody TSV for the brief. A repeated slot must keep the same words and pronunciation. |
| `pool` | Annotated candidate TSV. Requires a brief. Either a pool or a manuscript is required. |
| `pool_readings` | Like `readings`, keyed by candidate ID and then token index. |
| `top`, `beam` | Number of drafts requested and beam width. Defaults are 3 and 128. Use positive integers with top at most beam. A finite beam may prune a solution. |

For example, a manuscript with two one-character lines containing 行 can specify different readings.

```toml
format = 1
language = "mandarin"
manuscript = "lines.txt"
readings.1.1 = "xing2"
readings.2.1 = "hang2"
```

The return analysis uses literal text identities, so both occurrences stay fixed. The input reader reports unresolved words and ambiguous token positions before exporting. A project with only a pool does not produce a manuscript analysis. When both are supplied the manuscript and ranked drafts are scored independently. Reordering the manuscript is an editorial operation. The optional score describes the original manuscript. To check an edit against notes, use it as the manuscript and adjust any position-specific readings.

Consult the [language guide](languages.md) and [Mandarin pronunciation guide](mandarin.md). Japanese needs explicit readings for unspaced segments containing kanji. German needs explicit syllables, stress and a rhyme key. English dictionaries must contain syllabic CMU entries. The library also supports logging unpitched entries at import.

## Interpreting a result

- `scan.tsv` lists one row per retained manuscript line. Japanese counts morae. Other languages count syllables.
- `returns.tsv` has one row per return. The original is included in the option count. A zero minimum means no change is possible. Group zero identifies a fixed adjacent predecessor. For other groups look up the matching group in `blocks.tsv` and take the source column. This representation avoids a quadratic list for highly repetitive texts.
- `links.tsv` lists the longest normalized handoff between each adjacent pair that shares one. Chinese and Japanese use characters. English and German use words.
- `run.toml` records the inputs and generated contents by SHA-256, plus versions, language, and where applicable the decimal number of admissible orders. Keep the project, the package commit and the input files. The record does not contain private paths.
- For a brief with a pool, inspect the drafts, per-line analyses, score tables and summary together. An invalid manuscript prevents the whole run. Outputs are held in memory, so process one work at a time for large collections.

The package can test constraints and suggest alternatives within supplied material. Selecting imagery, editing spoken phrasing and evaluating a reader's response remain separate decisions.
