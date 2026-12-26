# AlmostPoetics.jl

English lyric writing and vocal phrasing for Julia 1.13 and newer. The package uses the TOML standard library. Run the tests from this folder with the current Julia release.

```sh
julia --startup-file=no --project=. -e 'using Pkg; Pkg.test()'
```

[Package metadata](Project.toml) · [Tests](test/runtests.jl)

## Writing and checking

- [English](src/English.jl) reads CMU-style pronunciations, scans lines and compares rhymes. Unknown words and unresolved variants remain visible. Use `prefer!` for a default or supply a reading for each ambiguous word.
- [Sequence](src/Sequence.jl) ranks combinations of authored lines under a brief. The jump between two images is cosine distance between annotations supplied by the writer. An independent mood vector can keep the emotion steady as the images change.
- [Workshop](src/Workshop.jl) expands a local grammar and finds repeated lines. [Review](src/Review.jl) checks manuscripts, compares settings and prints drafts and annotations. [Score](src/Score.jl) aligns sung syllables to note accents.
- [Trace](src/Trace.jl) checks the links a writer wants to preserve and finds a recurring pitch and rhythm pattern in a vocal score. It does not judge emotional effect or infer poetic intent.

## A leap and its return

`imagetrace(songs, table)` accepts a dictionary whose keys are song IDs and whose values are vectors of lyric lines. Pass an IO or a path for the table. The header fields are `from_song`, `from_line`, `from_image`, `to_song`, `to_line`, `to_image` and `connection`, separated by tabs.

Use one-based sung line numbers from `readlyrics`. Include repeated lines. Exclude blank lines, headings and section labels. Quote a continuous phrase from each end. Matching ignores case and punctuation between words. Write down what connects the two images, then leave that explanation out of the lyric.

The result labels adjacent lines as `turn`, a later line as `return`, and two songs as `across`. Bad line numbers, stale phrases, duplicate connections, missing explanations and backward links within a song fail with a row number. A change elsewhere in a line can still change its meaning. Read the revised passage aloud.

## What repeated in the tune?

`motifmatches(notes, beats, span; tolerance=1/8)` takes MIDI pitches, strictly increasing onset positions in quarter-note beats and a one-based source range. Each result is a starting position, including the source. Pitches must match exactly. Each onset is measured from its own phrase start. At 108 BPM the default allowance is about 69 ms.

Choose syllable attacks to compare words or every note to include written turns. The function checks one melodic line. It ignores timbre, loudness, durations and pitch bends. A high count alone tells you little about how memorable the song is.
