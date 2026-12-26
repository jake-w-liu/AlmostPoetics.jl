module AlmostPoetics

using TOML

export lexicon, scanline, tokenize, rhymekind, jump, readbrief, readpool, readmelody, buildmelody,
       compose, statistics, prefer!, scorecard, alignnotes, readlyrics, songreport,
       review, experiment, audit, variations, repeats, albumcheck, imagetrace, motifmatches

check(ok, msg) = ok || throw(ArgumentError(msg))
include("English.jl")
include("Trace.jl")
include("Melody.jl")
include("Composition.jl")
include("Sequence.jl")
include("Score.jl")
include("Review.jl")
include("Workshop.jl")

end
