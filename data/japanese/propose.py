"""Stream line context and exact Julia token boundaries to a pinned, local MeCab.

The line is followed by optional annotations and its segments, all fields separated by tabs. Output is
one row per segment in input order. A missing reading never drops a character
or silently shifts another word into the gap.
"""
from hashlib import file_digest
from importlib.metadata import version
import os
from pathlib import Path
import sys


PROVIDER = "fugashi-1.5.2+unidic-lite-1.0.8"
FILES = {
    "sys.dic": "122c4c91f026bf4b65bbe2dfd8b9f8eeb6ab56d8eb2a7287a68bca75708ba513",
    "unk.dic": "e3b92803feeb6c2712c796b905317ec192a59729d2c1e92b2728d454169541c4",
    "matrix.bin": "88fb99efe1075d9b8b40e01bb2751e4095f1612618f2490af776eb5ed39190a9",
    "char.bin": "dd31396563d8924645b80fd3c9aa7b13ca089d7748f25553a1d6bc3f9b511ae8",
    "dicrc": "fcd17f35752de1417859a15e2e1f043d666da03f36dc632e8c0ed46887883a59",
}


def engine():
    if f"fugashi-{version('fugashi')}+unidic-lite-{version('unidic-lite')}" != PROVIDER:
        raise RuntimeError("unexpected Japanese reader versions")
    import fugashi
    import unidic_lite
    directory = Path(unidic_lite.DICDIR)
    for name, digest in FILES.items():
        with (directory / name).open("rb") as f:
            if file_digest(f, "sha256").hexdigest() != digest:
                raise RuntimeError(f"UniDic integrity check failed for {name}")
    tagger = fugashi.Tagger(f'-r "{os.devnull}" -d "{directory}"')
    dictionaries = tagger.dictionary_info
    if len(dictionaries) != 1 or not Path(dictionaries[0]["filename"]).samefile(directory / "sys.dic"):
        raise RuntimeError("unexpected MeCab dictionary")
    return tagger


def analyze(tagger, line):
    # All positions use Unicode code points. Julia provides its own tokenizer
    # output so Python never approximates its Unicode letter/mark/number rules.
    nodes = {}
    offset = 0
    for node in tagger(line):
        start = line.find(node.surface, offset)
        if not node.surface or start < 0 or line[offset:start].strip():
            raise ValueError("unexpected MeCab token boundaries")
        offset = start + len(node.surface)
        nodes[start] = (offset, None if node.is_unk else node.feature.pron)
    if line[offset:].strip():
        raise ValueError("incomplete MeCab analysis")
    return nodes


def propose(tagger, line, words, marks=()):
    """Use original MeCab context except where a ruby splits an existing node."""
    nodes = analyze(tagger, line)
    annotated = {}
    for start, stop, reading in marks:
        if start < 0 or stop <= start or stop > len(line):
            raise ValueError("invalid ruby boundaries")
        # Reanalyze just the exposed edges. No reading of a whole node may
        # spill over into the annotated text, even at an inflection boundary.
        for left, (right, _) in list(nodes.items()):
            if right <= start or left >= stop:
                continue
            del nodes[left]
            for a, b in ((left, start), (stop, right)):
                if a < b:
                    for k, (end, p) in analyze(tagger, line[a:b]).items():
                        nodes[k + a] = end + a, p
        nodes[start] = (stop, reading)
        annotated[start] = reading
    offset = 0
    for word in words:
        start = line.find(word, offset)
        if start < 0 or not word:
            raise ValueError("invalid segment boundaries")
        offset = start + len(word)
        parts = []
        marked = 0
        while start < offset:
            end, pron = nodes.get(start, (None, None))
            if not pron or pron == "*" or end > offset:
                yield word, "unknown", ""
                break
            marked += start in annotated
            parts.append(pron)
            start = end
        else:
            status = "inferred" if not marked else ("ruby" if marked == len(parts) else "mixed")
            yield word, status, "".join(parts)


def main():
    tagger = engine()
    print(PROVIDER)
    for raw in sys.stdin:
        text, annotations, *words = raw.rstrip("\n").split("\t")
        marks = []
        for item in annotations.split():
            left, right, pron = item.split(":")
            marks.append((int(left), int(right), pron))
        for result in propose(tagger, text, words, marks):
            print(*result, sep="\t")


if __name__ == "__main__":
    main()
