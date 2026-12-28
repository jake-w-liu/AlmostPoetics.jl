module AlmostPoetics

using TOML, SHA

export japaneseproposals, japaneselexicon, japaneseruby, germanlexicon, proposeproject,
       returnassignment, linkretention, linkorders, linkassignment, linkskept, lexicon, mandarin, japanese, german, readings, scanline, tokenize, rhymekind, jump, readbrief, readpool, readmelody, buildmelody,
       compose, draftsearch, statistics, prefer!, scorecard, alignnotes, readlyrics, songreport,
       review, experiment, audit, variations, repeats, albumcheck, imagetrace, motifmatches,
       returnplan, predecessors, returnedit, exchange, pairchanges, keptwindow, linedepths, pairorders, returncontrast, readingprofile, relaylinks,
       runproject, verifyproject

check(ok, msg) = ok || throw(ArgumentError(msg))
include("Pronunciation.jl")
include("English.jl")
include("Mandarin.jl")
include("Readings.jl")
include("GermanData.jl")
include("JapaneseData.jl")
include("Trace.jl")
include("Melody.jl")
include("Composition.jl")
include("Sequence.jl")
include("Returns.jl")
include("Relations.jl")
include("Score.jl")
include("Review.jl")
include("Workshop.jl")
include("Providers.jl")
include("Project.jl")

end
