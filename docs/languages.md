# Writing and comparing versions

Use `returnplan(lines; labels)` for one poem in reading order. Supply literal strings or positive integer identities. Each endpoint and every occurrence of every repeated string stays fixed. A label can be a count, a stress pattern or a tuple of features like `(length, speaker)`. Omit labels when line length may vary. The count includes the original.

In [the example](../examples/returns.jl), `predecessors(plan,3)` lists original line indices. A singleton list means the immediate context cannot change. These lists include the current predecessor. A block of k unique lines costs 2k changed positions to exchange. Listing all alternatives for every return can require quadratic output. The [benchmark](../benchmark/returns.jl) separates group construction, the full index vector for one edit, and the list for one target. `returnedit(plan,3,4)` places line four immediately before position three and returns the complete permutation with the minimum number of changed positions. The implementation groups runs of nonrepeated lines by the enclosing pair and the full sequence of labels.

For an image vector per position, `returncontrast(plan,i,images)` selects the alternative furthest from the original predecessor in cosine distance. A fixed return yields `nothing`. These features come from the writer. A repeated line can change meaning even if its vector stays the same.

For a ranked draft, `readingprofile(brief,path)` reports adjacent jumps and absolute mood changes in performed order, including repeated slots. Supply `order` to study another sequence of slot indices. `statistics` and `compose` retain the original distinct-slot objective.

`relaylinks(["我拾起影子","影子替我回家"]; unit=:character)` finds the longest exact suffix repeated as the next prefix. Use `:word` for spaces and `minimum` for the shortest match. This checks a local verbal link. It cannot infer an unstated link between images.

## German

Use [germanlexicon](german.md) for offline proposals. For an editorial dictionary, give one word per row, one syllable per field and an editorial rhyme key after the bar. Mark stress with 0, 1 or 2 as in English. Capitalization is ignored. Exact rhyme and stress alignment are supported. Use one entry per pronunciation and select ambiguous readings by token index or numbered transcription.

```julia
using AlmostPoetics
de = german(IOBuffer("Das das0 | as\nFenster fɛns1 tɐ0 | ɛnstɐ"))
scanline(de,"Das Fenster").count  # 3
```

## Japanese

Use [japaneseproposals](japanese.md) to propose readings with a pinned local copy of UniDic. Use `japaneseruby` for explicit source glosses. In the manual mode, use full-width kana or give a spelling and a kana reading per dictionary row. A segment ends at whitespace or punctuation. Explicit readings take precedence over implicit kana in both lookup and scanning. For unspaced kanji text provide a reading for the whole segment. Use the intended spoken form for particles. The manual mode uses no automatic segmentation. Neither mode infers pitch accent.

```julia
using AlmostPoetics
jp = japanese(IOBuffer("今日 きょう"))
s = scanline(jp,"今日、きって")
[u.phones for u in s.units]  # きょ, う, き, っ, て
```

Japanese uses morae in all count fields, including `line_syllables`. Small kana attach to the preceding full kana. A long mark, ん and っ each count once. The scanner checks attachment, leaving phonotactic review to the writer. Use `rhyme="none"` and open attacks (`?`) with explicit holds (`-`). For a written score call `scorecard(io,brief,scans)`. The output uses mora and kana columns. See the [Mandarin guide](mandarin.md) for Chinese.

These choices support close reading of lines such as early Rilke's, and experiments with the kinds of imagery in 谷川俊太郎, 蘇淺 and 蘇紹連. No poet-specific generator or trained model is included.
