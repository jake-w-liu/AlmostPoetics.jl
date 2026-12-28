const IMAGE_HEADER = "from_song\tfrom_line\tfrom_image\tto_song\tto_line\tto_image\tconnection"

function anchor(songs, key, number, phrase, row)
    context = "image table row $row, $key line $number"
    check(haskey(songs, key), "$context: unknown song")
    lines = songs[key]
    line = tryparse(Int, number)
    check(lines isa AbstractVector && firstindex(lines) == 1 &&
          line !== nothing && 1 <= line <= length(lines), "$context: invalid line")
    check(lines[line] isa AbstractString, "$context: expected lyric text")
    image = join(tokenize(phrase), ' ')
    words = join(tokenize(lines[line]), ' ')
    # Bound both ends so that "ring" cannot match the end of "spring".
    check(!isempty(image) && occursin(" $image ", " $words "), "$context: missing phrase '$phrase'")
    (key, line, image)
end

"""
    imagetrace(songs, table)

Validate a writer's image connections against a dictionary of song IDs and lyric
lines from readlyrics. The TSV may be an IO or a path. Line numbers count sung
lines, including repeats. Within a song links run forward. Across songs they
follow the writer's direction. Each row quotes two contiguous phrases and gives
a reason. Matching uses tokenize. This checks the text, not the interpretation.
"""
function imagetrace(songs::AbstractDict, io::IO)
    check(readline(io) == IMAGE_HEADER, "expected TSV header $IMAGE_HEADER")
    seen = Set{Tuple{Tuple{String,Int,String},Tuple{String,Int,String}}}()
    rows = NamedTuple[]
    for (i, raw) in enumerate(eachline(io))
        row = i + 1
        fields = String.(strip.(split(raw, '\t'; keepempty=true)))
        check(length(fields) == 7 && all(!isempty, fields), "image row $row needs seven fields")
        source = anchor(songs, fields[1], fields[2], fields[3], row)
        target = anchor(songs, fields[4], fields[5], fields[6], row)
        a, x, _ = source
        b, y, _ = target
        check(a != b || x < y, "image row $row must move forward in the song")
        check(!in((source, target), seen), "duplicate connection on image row $row")
        push!(seen, (source, target))
        kind = a != b ? :across : y == x + 1 ? :turn : :return
        push!(rows, (; kind, from_song=a, from_line=x, from_image=fields[3],
                      to_song=b, to_line=y, to_image=fields[6], connection=fields[7]))
    end
    check(!isempty(rows), "image table has no connections")
    rows
end
imagetrace(songs::AbstractDict, path::AbstractString) = open(io -> imagetrace(songs, io), path)

"""
    motifmatches(notes, beats, span; tolerance=1/8)

Return all one-based starts, including overlaps and the original, of a contiguous
pitch and rhythm pattern in a monophonic line. The range selects the source notes.
Match exact MIDI pitches and compare each onset relative to its own phrase start.
The default tolerance allows a thirty-second note in quarter-note beats.
Durations and pitch bends are outside this test.
"""
function motifmatches(notes::AbstractVector, beats::AbstractVector, span::UnitRange{<:Integer};
                      tolerance=1/8)
    Base.require_one_based_indexing(notes, beats)
    check(length(notes) == length(beats), "one onset required per pitch")
    check(!(eltype(span) <: Bool) && 1 <= first(span) <= last(span) <= length(notes), "invalid source span")
    check(tolerance isa Real && !(tolerance isa Bool) && isfinite(tolerance) && tolerance >= 0,
          "expected a finite, nonnegative beat tolerance")
    check(all(n -> n isa Integer && !(n isa Bool) && 0 <= n <= 127, notes), "expected MIDI pitches")
    check(all(t -> t isa Real && !(t isa Bool) && isfinite(t), beats), "invalid beat")
    # Relative triplet positions must survive translation by whole bars.
    # Widen exact input before subtraction to avoid overflow or lost fractions.
    time = if eltype(beats) <: Integer
        signed.(widen.(beats))
    elseif all(t -> t isa Union{Integer,Rational}, beats)
        big.(beats)
    else
        Float64.(beats)
    end
    check(all(isfinite, time) && all(i -> time[i] > time[i-1], 2:length(time)) &&
          isfinite(last(time) - first(time)), "expected strictly increasing, finite beat positions")
    start = Int(first(span))
    width = Int(last(span)) - start
    function agrees(i, k)
        notes[i+k] == notes[start+k] || return false
        dt = time[i+k] - time[i]
        abs(dt - (time[start+k] - time[start])) <= tolerance
    end
    [i for i in 1:(length(notes)-width) if all(k -> agrees(i, k), 0:width)]
end

"""
    relaylinks(lines; unit=:word, minimum=1)

Find the longest literal handoff from the end of each line to the start of
the next. Use :word for token sequences or :character for sequences of letters
and numbers, including kana. Punctuation is ignored. Positions are one-based.
This measures exact overlap, without morphological or semantic equivalence.
"""
function relaylinks(lines::AbstractVector;unit=:word,minimum::Integer=1)
    Base.require_one_based_indexing(lines)
    check(unit in (:word,:character),"choose :word or :character")
    check(!(minimum isa Bool) && minimum>=1,"minimum overlap must be positive")
    check(!isempty(lines) && all(x->x isa AbstractString,lines),"expected nonempty text lines")
    # Compare the suffix only as far back as the next line can reach.
    pieces = unit==:word ? tokenize.(lines) :
             [[c for c in wordkey(s) if isletter(c)||isnumeric(c)] for s in lines]
    check(all(!isempty,pieces),"every line needs a letter or number")
    links = NamedTuple{(:from,:to,:width,:shared),Tuple{Int,Int,Int,String}}[]
    for i in 2:length(pieces)
        a,b=pieces[i-1],pieces[i]
        limit=min(length(a),length(b))
        limit<minimum && continue
        n=relaywidth(a,b,limit)
        if n>=minimum
            push!(links,(from=i-1,to=i,width=n,shared=join(view(b,1:n),unit==:word ? " " : "")))
        end
    end
    links
end

# Prefix function on the right line. On a mismatch, reuse the longest
# prefix that is still a suffix. Scan only the relevant tail of the left.
function relaywidth(a,b,limit)
    a[end]==b[limit] && view(a,length(a)-limit+1:length(a))==view(b,1:limit) && return limit
    prefix = zeros(Int,limit)
    k=0
    for i in 2:limit
        while k>0 && b[k+1]!=b[i]
            k=prefix[k]
        end
        b[k+1]==b[i] && (k+=1)
        prefix[i]=k
    end
    k=0
    for i in (length(a)-limit+1):length(a)
        while k>0 && b[k+1]!=a[i]
            k=prefix[k]
        end
        b[k+1]==a[i] && (k+=1)
    end
    k
end
