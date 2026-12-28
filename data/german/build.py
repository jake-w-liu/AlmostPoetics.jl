"""Build the German word table with Python 3 and the pinned IPA source.

Run 'python3 data/german/build.py --download' or pass a local de.txt file.
Use --output PATH for a separate check.  No downloads during Julia use.
"""
import argparse
from collections import Counter, defaultdict
import hashlib
from pathlib import Path
import re
import tempfile
from urllib.request import urlopen

REVISION = "972cd67dd5f96bc5660e28070cde26e3928abcd7"
URL = "https://raw.githubusercontent.com/open-dict-data/ipa-dict/" + REVISION + "/data/de.txt"
DIGEST = "d36d11dbcc226468a22f0fb3a0794ee0ce142bf277e26e517a8bfd0de1ec2653"
VOCALIC = frozenset("aɑɐæeɛəɜɘiɪoɔøœuʊyʏʌɒɨʉɤɯɚãõ")
CONSONANTS = frozenset("bcdfghjklmnpqrstvwxzçðŋɡɟɥɦɫɬɱɲɹɾʀʁʂʃʈʋʎʒʔʕθ")
# Every non-marker part is retained once. A tie bar binds an affricate.
PART = re.compile(r"[ˈˌ]|[a-zɑɐæɛəɜɘɪɔøœʊʏʌɒɨʉɤɯɚãõçðŋɡɟɥɦɫɬɱɲɹɾʀʁʂʃʈʋʎʒʔʕθ](?:͡[sʃʒzf])?[ːˑ̯̩̥̺̝̃̍̊̑̆ʰʲ̪̚ʶ̞ˠ]*")
STRESS = {"ˈ":1, "ˌ":2}
ONSET = frozenset("bl bʁ bɹ br dʁ dr fl fʁ fr ɡl ɡʁ ɡr kl kʁ kr kn kv pl pʁ pr ʃl ʃm ʃn ʃp ʃt ʃv ʃʁ tʁ tr".split())
WORD = re.compile(r"[A-Za-zÄÖÜäöüßẞ]+(?:'[A-Za-zÄÖÜäöüßẞ]+)*")


def convert(ipa):
    """Map an IPA reading to the Julia German format or decline an unsafe parse."""
    parts = PART.findall(ipa)
    if not parts or "".join(parts) != ipa:
        return None
    phones, nuclei, stress, starts = [], [], [], []
    mark = None
    for p in parts:
        if p in STRESS:
            if mark is not None:
                return None
            mark = len(phones), STRESS[p]
            continue
        is_vowel = p[0] in VOCALIC
        syllabic = "̩" in p or "̍" in p
        glide = "̯" in p or "̑" in p
        if (syllabic and (glide or is_vowel)) or (glide and not is_vowel):
            return None
        if syllabic or (is_vowel and not glide):
            nuclei.append(len(phones))
            starts.append(mark[0] if mark else None)
            stress.append(mark[1] if mark else 0)
            mark = None
        phones.append(p)
    if mark or not nuclei:
        return None
    if len(nuclei) == 1 and stress == [0]:
        stress[0] = 1  # citation form, not contextual prominence
    if stress.count(1) != 1 or starts[0] not in (None, 0):
        return None
    # Stress marks give a boundary. Else take a common onset cluster or a
    # single consonant, never cutting across a nucleus or after an offglide.
    starts[0] = 0
    for j in range(1,len(nuclei)):
        if starts[j] is not None:
            continue
        k = nuclei[j]
        # German /i̯/ and /u̯/ after a consonant can introduce the next
        # nucleus (Familie). Leave diphthong offglides with the vowel.
        if (k-2 > nuclei[j-1] and phones[k-1] in ("i̯","u̯","y̯")
                and phones[k-2][0] in CONSONANTS):
            k -= 1
        if k-1 > nuclei[j-1] and phones[k-1][0] in CONSONANTS:
            k -= 1
            if k-1 > nuclei[j-1] and phones[k-1] + phones[k] in ONSET:
                k -= 1
        starts[j] = k
    starts.append(len(phones))
    units = ["".join(phones[a:b])+str(s) for a,b,s in zip(starts,starts[1:],stress)]
    rime = "".join(phones[nuclei[stress.index(1)]:])
    return " ".join(units) + " | " + rime


def build(raw, output):
    if hashlib.sha256(raw).hexdigest() != DIGEST:
        raise ValueError("expected the pinned ipa-dict data/de.txt SHA-256")
    counts = Counter()
    rows = defaultdict(dict)
    for line in raw.decode("utf-8").splitlines():
        word, reads = line.split("\t")
        counts["raw"] += 1
        if not WORD.fullmatch(word) or (len(word)>1 and word.isupper()):
            counts["excluded spelling"] += 1
            continue
        for ipa in reads.strip("/").split("/, /"):
            field = convert(ipa)
            if field is None:
                counts["excluded transcriptions"] += 1
                continue
            # A selectable sequence of syllables and stresses needs a single rhyme key.
            seq, rime = field.split(" | ")
            known = rows[word.lower()].setdefault(seq,rime)
            if known != rime:
                raise ValueError(f"conflicting rhyme keys for {word} {seq}")
    output = Path(output)
    with tempfile.NamedTemporaryFile(dir=output.parent, delete=False) as f:
        tmp = Path(f.name)
    try:
        with tmp.open("w",encoding="utf-8",newline="\n") as f:
            for key in sorted(rows):
                for seq, rime in rows[key].items():
                    f.write(f"{key}\t{seq} | {rime}\n")
        print(dict(counts))
        print(len(rows),"keys",sum(map(len,rows.values())),"readings")
        print(hashlib.sha256(tmp.read_bytes()).hexdigest(),output)
        tmp.chmod(0o644)
        tmp.replace(output)
    finally:
        tmp.unlink(missing_ok=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    src = parser.add_mutually_exclusive_group(required=True)
    src.add_argument("--download", action="store_true")
    src.add_argument("source", type=Path, nargs="?")
    parser.add_argument("--output",type=Path, default=Path(__file__).with_name("dictionary.tsv"))
    args = parser.parse_args()
    if args.download:
        with urlopen(URL,timeout=120) as response:
            data=response.read()
    else:
        data=args.source.read_bytes()
    build(data,args.output)
