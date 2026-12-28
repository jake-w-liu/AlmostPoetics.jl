# Reviewing Japanese readings

The package counts **morae**. A small kana joins its base in きょ. In
きょー the length mark has its own position. The っ in きって and the ん in
ほん also have their own positions. These counts do not establish pitch
accent, literary interpretation, or how long a singer holds a sound.

## Install an optional local reader

Use [uv](https://docs.astral.sh/uv/) and a POSIX shell. From the checkout run

```sh
sh data/japanese/install.sh
ALMOSTPOETICS_TEST_JAPANESE=1 julia --startup-file=no --project=. \
  -e 'using Test, AlmostPoetics; include("test/japanese_data.jl")'
```

The installer uses the network to set up a Python 3.12 environment at
`~/.local/share/AlmostPoetics/ja-unidic`. It pins the downloaded distributions
by SHA-256 and requires a compatible binary wheel for Fugashi. Tested on
macOS arm64 with Julia 1.13.5. The installer prints the provider ID after
opening and validating the dictionary. Neither installation nor a network
connection is needed to replay the editable reading files.

- [Fugashi 1.5.2](https://pypi.org/project/fugashi/1.5.2/) supplies a MeCab
  interface. Its wheel carries MIT and BSD-3-Clause notices.
- [unidic-lite 1.0.8](https://pypi.org/project/unidic-lite/1.0.8/) includes
  a modified [UniDic](https://unidic.ninjal.ac.jp/) 2.1.2. The wrapper is
  available under MIT and the dictionary under BSD. See the installed
  `LICENSE.unidic` and `dicdir/BSD` files for the terms. No dictionary
  binary is redistributed here.

## Inspect a proposed scan

```julia
using AlmostPoetics
lines = ["今日は、切手一枚を窓に貼った。", "コーヒー、キャベツ。"]
p = japaneseproposals(lines)
println(p.provider)
print(p.report)
@assert readings(p.lexicon,"今日は") == ["きょ ー わ"]
@assert [scanline(p.lexicon,x).count for x in lines] == [17,7]
d = japanese(IOBuffer(p.dictionary))
@assert scanline(d,lines[1]).count == 17
```

`japaneselexicon(lines)` returns just the lexicon. Pass a manuscript as an
iterable of UTF-8 lines, or pass a single line. Tabs, embedded newlines and
NUL are rejected. Batch the lines together. Each call verifies the provider
versions and dictionary files once and analyzes each line locally, preserving
its context. No manuscript text goes on the command line or to a web service.
For an alternative installation supply the absolute path to a trusted Python
executable with `python=...`.

The reader uses UniDic’s pronunciation field. For example, the particle は
can read わ. Punctuation and spaces delimit the segments seen by `scanline`.
The TSV gives one row per segment with one-based line and segment numbers,
its normalized spelling, source and space-separated morae. Empty and
punctuation-only lines retain their line numbers and have no rows.

| Source | How to interpret it |
|---|---|
| `inferred` | MeCab found pronunciations across this segment. Review them. |
| `literal` | The reader fell back to the ordinary kana rule. |
| `unknown` | No usable reading covers the whole segment. |
| `override` | A supplied whole-segment entry takes precedence. |
| `ruby` | Explicit inline annotations cover the whole segment. |
| `mixed` | The reader supplied some of the segment around explicit annotations. |

Save `p.report` for review. Save `p.dictionary` in a new UTF-8 text file,
edit the kana in its second column, and use `japanese(path)` to replay it.
The file contains one spelling and one continuous kana reading per row.
If contexts disagree, all distinct readings remain available in encounter
order. Choose with `scanline(d,line; choices=Dict(1=>2))`. An unresolved
occurrence withholds that spelling across the whole batch. A report row
describes that occurrence. Check the final lexicon for usable alternatives.

## Supply editorial readings

```julia
choices = japanese(IOBuffer("今日 きょう\n今日 こんにち"))
d = japaneselexicon("今日、窓"; overrides=choices)
@assert ismissing(scanline(d,"今日").count)
@assert scanline(d,"今日"; choices=Dict(1=>2)).count == 4
```

An override matches the complete segment. To mark only a word inside an
unspaced phrase, use `japaneseruby`. It accepts the explicit full-width
`｜base《kana》` form, with no spaces inside. It keeps blank lines, punctuation
and capitalization in `.lines`. A whole-segment override still takes priority.
When the reader cannot cover a segment, it keeps the marked readings and
uses literal kana for the rest if possible. For example, `｜は《わ》ゔ` reads
`わ ゔ`. An unknown unmarked kanji leaves the segment unresolved.

```julia
r = japaneseruby(["｜瞳《め》を閉じる。", "", "｜瞳《ひとみ》"])
@assert r.lines == ["瞳を閉じる。", "", "瞳"]
@assert scanline(r.lexicon,r.lines[1]).count == 5
@assert scanline(r.lexicon,r.lines[3]).count == 3
```

This utility expects plain text with explicit annotations. It does not parse
HTML, implicit Aozora ruby, or arbitrary bracket syntax. When a span cuts
through a MeCab token the reader analyzes the exposed fragment again. Review
the neighboring kana too. Modern dictionary proposals can miss older usage,
names, special readings, and deliberate changes by a poet. A complete count
only establishes that a reading was available. For example, an edition can
assign 瞳 one mora (め) where the modern reading ひとみ has three.
