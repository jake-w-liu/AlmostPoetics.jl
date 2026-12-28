module AlmostPoetics

using TOML, SHA

export lexicon, mandarin, japanese, german, readings, scanline, tokenize, rhymekind, jump, readbrief, readpool, readmelody, buildmelody,
       compose, draftsearch, statistics, prefer!, scorecard, alignnotes, readlyrics, songreport,
       review, experiment, audit, variations, repeats, albumcheck, imagetrace, motifmatches,
       returnplan, predecessors, returnedit, returncontrast, readingprofile, relaylinks,
       runproject, verifyproject

check(ok, msg) = ok || throw(ArgumentError(msg))
include("Pronunciation.jl")
include("English.jl")
include("Mandarin.jl")
include("Readings.jl")
include("Trace.jl")
include("Melody.jl")
include("Composition.jl")
include("Sequence.jl")
include("Returns.jl")
include("Score.jl")
include("Review.jl")
include("Workshop.jl")
include("Project.jl")

end
