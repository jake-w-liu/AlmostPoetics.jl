# AlmostPoetics.jl

English lyric writing and vocal phrasing for Julia 1.13 and newer. The package uses the TOML standard library. Run the tests from this folder with the current Julia release.

```sh
julia --startup-file=no --project=. -e 'using Pkg; Pkg.test()'
```

[Package metadata](Project.toml) · [Tests](test/runtests.jl)

## Start with a melody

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

For an annotated candidate table, `review(config, pool; melody)` ranks drafts before a manuscript exists. Add scans as a third positional argument to check a chosen manuscript. Supply either the distinct lines in slot order or all performed lines with their repeats. The ranking uses writer-supplied annotations. It cannot assess the sound of a tune.

### When only the syllable counts are known

Set `line_syllables = [5, 7, 5]` for three distinct lines. Optionally add `stress = ["??1?1", "", "??1?1"]`. An empty template leaves stress open. The scorecard lists syllables without assigning new notes. The older `syllables = [5, 7]` still means an inclusive range for every line. Any supplied range, exact counts and melody must agree.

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
