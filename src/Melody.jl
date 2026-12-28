const melody_header = "phrase\tslot\tbeat\tduration\tmidi\tsyllable\tstress"

# Each row is a note, including every note of a melisma. Rests are gaps
# between the end of a note and the next onset, in quarter-note beats.
struct VocalNote
    phrase::Int
    slot::Int
    beat::Float64
    duration::Float64
    midi::Int
    syllable::Int
    stress::Char
end

struct Melody
    notes::Vector{VocalNote}
    slots::Vector{Int}      # performed phrase -> unique lyric slot
    stress::Vector{String}  # intersected across all uses of each slot
end

function mergeaccent(a::Char,b::Char,where)
    check(a=='?' || b=='?' || a==b,"conflicting stress $where")
    a=='?' ? b : a
end

function readnote(line, row)
    fields = strip.(split(line,'\t'; keepempty=true))
    check(length(fields)==7, "expected seven fields on melody row $row")
    function number(T,i)
        n = tryparse(T,fields[i])
        check(n!==nothing && isfinite(n), "invalid number on melody row $row column $i")
        n
    end
    shape = fields[7]
    check(shape in ("?","0","1","-"),"invalid accent on melody row $row")
    n = VocalNote(number(Int,1),number(Int,2),number(Float64,3),number(Float64,4),
                  number(Int,5),number(Int,6),only(shape))
    stop = n.beat + n.duration
    check(0<=n.midi<=127 && isfinite(stop) && stop>n.beat, "invalid note on melody row $row")
    n
end

"""
    readmelody(io_or_path)

Load a monophonic TSV with header `phrase slot beat duration midi syllable stress`
(tab-separated). Phrases and syllables start at 1 and increase without skips.
Number distinct lyric slots in order of first use. Reuse a slot for a refrain.
A new syllable takes 0, 1 or ? for stress. To extend the current syllable onto
the next contiguous note, repeat its number and mark that note with a dash.
Pickups may have negative beat positions.
"""
function readmelody(io::IO)
    check(readline(io)==melody_header, "expected melody header $melody_header")
    notes = VocalNote[]
    slots = Int[]
    templates = Vector{Char}[]
    line = Char[]
    function finish!()
        isempty(slots) && return
        id = last(slots)
        if id>length(templates)
            push!(templates,copy(line))
        else
            old = templates[id]
            check(length(old)==length(line),"different syllable counts on repeat of slot $id")
            for i in eachindex(old)
                old[i] = mergeaccent(old[i],line[i],"in slot $id syllable $i")
            end
        end
        empty!(line)
    end
    for (i,raw) in enumerate(eachline(io))
        row = i+1
        n = readnote(raw,row)
        if isempty(slots) || n.phrase!=length(slots)
            check(n.phrase==length(slots)+1,"out of order phrase on melody row $row")
            finish!()
            check(1<=n.slot<=length(templates)+1,"out of order slot on melody row $row")
            push!(slots,n.slot)
        end
        check(n.slot==last(slots),"slot changed within phrase on melody row $row")
        if !isempty(notes)
            p = last(notes)
            stop = p.beat + p.duration
            # Allow decimal round-off in beat arithmetic, never a second onset
            # at the same instant or a tie over an audible breath.
            close = isapprox(n.beat,stop; atol=8eps(max(1.0,abs(stop),abs(p.beat))),rtol=0)
            check(n.beat>p.beat && (n.beat>=stop || close),"overlap on melody row $row")
            check(n.stress!='-' || close,"held syllable crosses a rest on melody row $row")
        end
        if n.stress=='-'
            check(!isempty(line) && n.syllable==length(line),"invalid hold on melody row $row")
        else
            check(n.syllable==length(line)+1,"expected next syllable on melody row $row")
            push!(line,n.stress)
        end
        push!(notes,n)
    end
    check(!isempty(notes),"empty melody")
    finish!()
    Melody(notes,slots,String.(templates))
end
readmelody(path::AbstractString) = open(readmelody,path)

# Use the same constraint representation for expansion, search and review.
# The legacy two-element syllables field always means an inclusive range.
function constraints(raw,slots,melody)
    counts = get(raw,"line_syllables",nothing)
    if haskey(raw,"line_syllables")
        check(counts isa AbstractVector && length(counts)==slots &&
              all(n->n isa Int && n>0,counts),"line_syllables needs one positive integer per slot")
    end
    if !isnothing(melody)
        actual = length.(melody.stress)
        check(length(actual)==slots,"melody and scheme have different slot counts")
        check(isnothing(counts) || counts==actual,"line_syllables disagrees with melody $actual")
        counts = actual
    end
    limits = if haskey(raw,"syllables")
        raw["syllables"]
    else
        check(!isnothing(counts),"supply syllables, line_syllables or a melody")
        [minimum(counts),maximum(counts)]
    end
    check(limits isa Vector && length(limits)==2 && all(x->x isa Int,limits) &&
          1<=limits[1]<=limits[2],"invalid syllable range")
    stress = get(raw,"stress",fill("",slots))
    check(stress isa Vector && length(stress)==slots,"need one stress template per slot")
    merged = String[]
    for (i,s) in enumerate(stress)
        check(s isa String && (isempty(s) || (occursin(r"\A[01?]+\z",s) &&
              limits[1]<=length(s)<=limits[2])),"invalid stress template in slot $i")
        if !isnothing(counts)
            n = counts[i]
            check(limits[1]<=n<=limits[2],"slot $i needs $n syllables outside syllables range")
            check(isempty(s) || length(s)==n,"stress length conflicts with $n syllables in slot $i")
        end
        if !isnothing(melody)
            requested = melody.stress[i]
            s = isempty(s) ? requested : join(mergeaccent(a,b,"in slot $i") for (a,b) in zip(s,requested))
        end
        push!(merged,s)
    end
    tones = get(raw,"tones",nothing)
    if haskey(raw,"tones")
        check(tones isa Vector && length(tones)==slots,"need one tone template per slot")
        for (i,t) in enumerate(tones)
            check(t isa String && (isempty(t) || (occursin(r"\A[12345?]+\z",t) &&
                  limits[1]<=length(t)<=limits[2])), "invalid tone template in slot $i")
            check(isempty(t) || isnothing(counts) || length(t)==counts[i],
                  "tone length conflicts with count in slot $i")
            s = merged[i]
            check(all(==('?'),s), "Mandarin tones conflict with English stress in slot $i")
            check(isempty(t) || isempty(s) || length(s)==length(t),
                  "tone and stress lengths conflict in slot $i")
        end
    end
    limits, isnothing(counts) ? nothing : collect(Int,counts), merged, tones
end
