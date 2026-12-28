# Use a conservative spelling comparison. Keep the medial, ignore tone and
# undo the contractions and zero-initial spellings in Hanyu Pinyin, section 3.
# The two apical series are distinct from each other and from the vowel in 米.
const zero_initial = Dict(
    "yi"=>"i", "ya"=>"ia", "ye"=>"ie", "yao"=>"iao", "you"=>"iou",
    "yan"=>"ian", "yin"=>"in", "yang"=>"iang", "ying"=>"ing", "yong"=>"iong",
    "wu"=>"u", "wa"=>"ua", "wo"=>"uo", "wai"=>"uai", "wei"=>"uei",
    "wan"=>"uan", "wen"=>"uen", "wang"=>"uang", "weng"=>"ueng",
    "yu"=>"ü", "yue"=>"üe", "yuan"=>"üan", "yun"=>"ün")
const short_final = Dict("iu"=>"iou", "ui"=>"uei", "un"=>"uen")

function pinyinfinal(base)
    haskey(zero_initial,base) && return zero_initial[base]
    base in ("zi","ci","si") && return "i-z"
    base in ("zhi","chi","shi","ri") && return "i-zh"
    # Do not strip the onset of a syllabic consonant or interjection.
    base in ("m","n","ng","hm","hng","r") && return base
    if startswith(base, r"^[jqx]u")
        return "ü" * chop(base; head=2, tail=0)
    end
    final = replace(base, r"^(zh|ch|sh|[bpmfdtnlgkhjqxrzcs])"=>"")
    get(short_final,final,final)
end

function mandarinreading(code)
    base = chop(code)
    Reading{:mandarin}([Syllable(code,nothing,Int(last(code)-'0'))], [pinyinfinal(base)])
end

"""
    mandarin(; overlay=Dict())

Load an independent offline Mandarin lexicon for simplified and traditional
Han characters. Inspect readings with readings(d, "行"). Each token requires
one numbered syllable, using ü and 5 for a neutral tone. A replacement such
as overlay=Dict("行"=>["hang2","xing2"]) sets the complete local list for 行.
Only spellings in the bundled syllable inventory are accepted.
"""
function mandarin(; overlay::AbstractDict=Dict())
    groups = TOML.parsefile(joinpath(@__DIR__, "..", "data", "mandarin.toml"))
    mandarinlexicon(groups,overlay)
end

function mandarinlexicon(groups,overlay)
    d = Lexicon{:mandarin}()
    for (codes, chars) in groups
        entries = mandarinreading.(split(codes))
        for c in chars
            d[string(c)] = copy(entries)
        end
    end
    if !isempty(overlay)
        bases = Set(chop(code) for codes in keys(groups) for code in split(codes))
        for (word,codes) in overlay
            check(word isa AbstractString && occursin(r"\A\p{Han}\z",word) &&
                  tokenize(word)==[word],
                  "expected a single Han character in Mandarin overlay")
            check(codes isa AbstractVector && !isempty(codes) && allunique(codes) &&
                  all(c->c isa AbstractString && occursin(r"\A[a-züê]+[1-5]\z",c) &&
                         chop(c) in bases, codes), "invalid Mandarin readings for $word")
            d[word] = mandarinreading.(codes)
        end
    end
    d
end
