# 寫一首詩 · Mandarin guide

Run `julia --project=.` in the package folder. [門後](../examples/mandarin.jl) is a complete editable poem. The text, readings and image labels are all local.

## Scan a line

```julia
using AlmostPoetics
d = mandarin()
s = scanline(d, "重來")
s.variants                 # Dict(1 => 2)
readings(d, "重")          # ["zhong4", "chong2"]
s = scanline(d, "重來"; choices=Dict(1=>"chong2"))
[u.phones for u in s.units]  # ["chong2", "lai2"]
```

The scanner separates Han characters even without spaces. Positions count tokens starting at one. Punctuation takes no position. Simplified and traditional spellings have separate entries. A Latin word or numeral outside the lexicon appears in `s.unknown`. Write numerals as you intend to read them. Missing words and unresolved variants leave `s.count` missing and `s.units` empty.

Run `audit(stdout, lines, d)` to find readings that need attention. Choose by position when a character changes sound within the poem. Use `prefer!(d, "重", "chong2")` only when one reading holds throughout. To supply an alternative reading, `mandarin(overlay=Dict("綠"=>["lü4","lu4"]))` replaces that character’s entire list. Use lowercase numbered pinyin, including ü. The overlay checks spelling against the bundled syllable inventory. The writer decides which readings belong to the character.

## Draft and compare

1. Start with `line_syllables` for exact lengths or `syllables` for a range. One Han character occupies one syllable. Use one position per distinct line in `scheme`. For free verse, use dots and `rhyme = "none"`.
2. Optionally set `tones = ["????1", "", "??????5"]` to end the first line on tone 1 and the third on a neutral syllable. An empty string leaves a line open. A question mark allows any tone at that position.
3. Write alternatives directly, or use `variations` with a word list and a template such as `今天我比你{change}了`. Set common readings on the grammar's dictionary first. For readings that vary by line, use `readpool` with a dictionary keyed by candidate ID as in the example.
4. Assign image features and emotional annotations to each candidate. Use `compose` to compare combinations, `songreport` for the editing notes and `imagetrace` to connect quoted images across lines. You supply the language and its interpretation. The package checks and arranges alternatives.

For rhyme, use `rhyme = "perfect"` with matching scheme letters. The comparison uses [normalized pinyin finals](../src/Mandarin.jl), retaining the medial and ignoring tone. For example, 魚 and 旅 match. Zero initials and abbreviated spellings follow the [pinyin spelling rules](https://www.hanyupinyin.cn/hanyupinyinfangan/). The package separates the finals in 詩, 四 and 米. Repeating the same final character with the same reading counts as repetition. This narrow spelling test can miss poetic rhymes. Slant rhyme is available in English only.

## Set the words to a melody

Use the [melody TSV format](../README.md#fit-words-to-an-existing-melody). Set each new syllable's stress column to `?` and each continued syllable to `-`. Pass `melody` to `readbrief` or `review`. The note table from `scorecard(io, brief, scans)` retains pitches, timing, repeats and holds. The last columns are `pinyin` and `tone`. English stress alignment is unavailable for Mandarin.

Tones describe the selected dictionary readings. The package does not predict tone sandhi, merge erhua, choose context-dependent readings, infer classical 平仄 or evaluate how sung pitch affects intelligibility. A score can pass these constraints and still sound awkward. Check it aloud.

## Offline data

The [bundled table](../data/mandarin.toml) groups characters by their ordered readings. It contains 44,357 characters and 46,252 distinct character–reading pairs. The [builder](../data/build.jl) combines the [Unicode 17.0 Unihan](https://www.unicode.org/Public/17.0.0/ucd/) fields [kMandarin, kTGHZ2013, kXHC1983 and kHanyuPinlu](https://www.unicode.org/reports/tr38/). Coverage varies by character. The table is distributed with the [Unicode license](../data/UNICODE-LICENSE.md).

To reproduce the table, run `julia --startup-file=no data/build.jl /path/to/Unihan.zip` with Unicode 17.0.0 and `unzip` installed. The builder verifies the archive digest. Normal use needs neither the archive nor a network connection.
