# What changes when the same line comes back?

> 我替你關燈<br>
> 門後那條鉛筆線<br>
> 今天我比你大了<br>
> 我替你關燈

Replace 大 with 高. Now the pencil mark measures height. With 大, it can measure time. One possible reading is that the speaker has outlived the age of the person being addressed. The poem leaves that open.

## A reproducible comparison

Run `julia --startup-file=no --project=. examples/mandarin.jl`. The [example](../examples/mandarin.jl) holds the mood label fixed. Four binary features mark a domestic setting, physical height, calendar time and an explicit 我/你 pair. These are editorial choices. An independent reader might label the same lines differently.

[The search](../src/Sequence.jl) scores distinct slots. [The draft exporter](../src/Review.jl) expands repetitions afterwards. For the example, A is the lamp, B the pencil mark and C the change in height or age. For each adjacent pair the diagnostic takes the absolute difference between its cosine distance and a target of 0.8, then averages over pairs. Lower means closer to the specified target.

| C | Distinct A B C | Reading A B C A | Reading A C B A |
|---|---:|---:|---:|
| 大 | 0.2500 | 0.2667 | 0.2667 |
| 高 | 0.2541 | 0.2388 | 0.2388 |

Adding the return changes the ranking here. It is sensitive to the chosen target. On the grid below only 0.8 reverses the ranking.

```julia
include("examples/mandarin.jl")
b, paths = drafts()
winner(order, t) = argmin([sum(abs.(readingprofile(b,p; order).jumps .- t)) for p in paths])
[t for t in 0.0:0.05:1.0 if winner(1:3,t) != winner([1,2,3,1],t)]
```

The stronger observation concerns the last two columns. They agree for **every** target when the line vectors stay fixed. Both orders traverse AB, BC and CA once, in opposite directions. Cosine distance is symmetric. Any order-independent average of the same function of those distances must tie. This argument covers the image-distance component only. Emotional targets that vary by position can distinguish the orders.

## Research question

**When a concrete image and a leap in time exchange places, does an unchanged closing line acquire a different meaning while the emotion remains continuous?**

The paired orders keep the words, opening and closing identical. Both middle lines in this example have seven syllables. This makes the pair useful for testing a model that carries context across lines. The ranking reversal above supplies no evidence about reader preference.

Prior work sets a high bar for a novelty claim.

- 翟月琴 distinguishes several forms of return in modern Chinese verse and connects them to emotional experience in [回环新论](https://www.chinawriter.com.cn/n1/2020/0525/c432714-31722849.html). The first section treats opening and closing repetition directly.
- [Compose Like Humans](https://chenmengdx.github.io/papers/IJCNN2020.pdf) addresses coherence and novelty in modern Chinese poetry generation. [SongRewriter](https://aclanthology.org/2023.findings-acl.814/) controls content and rhyme in Chinese lyrics.
- [Micropoetry Meets Neurocognitive Poetics](https://www.frontiersin.org/journals/psychology/articles/10.3389/fpsyg.2021.737756/full) manipulates semantic cohesion and collects readers’ associations and ratings.
- [Kameya, Miyamoto and Utsumi](https://escholarship.org/content/qt8h91t1nz/qt8h91t1nz.pdf) model reading in sequence. Their equations 6–8 track changes in semantic activation, and Table 3 compares model measures with aesthetic ratings for Japanese poetry. An order-sensitive model alone would be a weak claim.

## Proposed test

1. Commission or write a set of original Mandarin poems from several writers. Pair A B C A with A C B A. Keep B and C interchangeable in syntax and length. Have separate readers screen for fluency. Include matched endings with a different final line to estimate the effect of order alone.
2. Randomly give each reader one version per poem. Ask them to paraphrase the final gesture before rating emotional continuity, surprise and liking separately. Use an independent opening-only group to establish the first reading of A. Blind the people coding interpretations to the poem version. Measure their agreement.
3. Predefine the main outcome as the change in the probability of a specified reinterpretation across the two orders. Choose the coding categories with a pilot on different poems. Specify a meaningful effect size and plan sample size by simulation. Include reader and poem effects and report uncertainty. Check whether continuity stays within a prespecified tolerance.
4. Compare a final-line-only baseline, the symmetric distance score and a model that updates its representation of A after each preceding line. Remove the history and the emotional features in separate comparisons. Freeze annotation rules and reserve whole writers for evaluation.
5. Publish the permitted texts, edit histories, pronunciation decisions, annotation protocol and reproducible analysis. Include close readings of both successes and counterexamples. If reader interpretations stay unchanged, or the order effect is equally strong without the return, narrow the claim accordingly.

The plausible contribution is a controlled test of reinterpretation at an unchanged line, with a known failure case for one common distance calculation. No reader study has been run. This targeted literature check does not establish priority.

## A stricter comparison

The [refrain analysis](languages.md) fixes the ordered pair counts and every repeated line at its original positions. The reversed cycle above does not meet those conditions. Use the [worked example](../examples/returns.jl) to find an admissible alternative or show why none exists. A change in the text alone does not establish an effect on readers.

## Joint edits

[Run the English example](../examples/linked.jl). Each pair in `returnassignment(plan, [5=>8,7=>2])` names a return and the original position of its requested predecessor. A successful result gives an index order, the minimum number of changed positions, and exact counts of completions and minimizing orders. Incompatible donor assignments return `nothing`. Read the edit with `lines[result.order]`.

`linkretention(plan, [(2,4),(6,8)])` treats the two pairs as undirected links between positions. Its exact fractions give the chance that a link remains at each location under a uniform random legal order. A different pair of rhyming lines may fill the same place. Independent sampling is available as a diagnostic. It ignores correlations and can assign an impossible combination.

`linkskept(plan, links, order)` tests one reordered text. A link says that the two lines at its positions rhyme. The text keeps the link if the two lines now standing at these positions are again a pair that the source links. A repeated line is the same line wherever it stands, so a link recorded at one of its copies holds for all of them. With `copies=:fixed` each copy counts as a line of its own. This stricter test was the only one before version 0.7. It rejects the exchange of two stanzas that end in the same refrain when each stanza is annotated separately, although the text keeps every rhyme.

`linkorders(plan, links; budget=250_000)` counts the legal orders whose text keeps every link. The result includes the number of surviving orders, minimum costs for each possible **alternative** lead-in keyed by (return, source), and one cheapest witness changing a lead-in if it exists. A missing key rules out the alternative. Use `linkorders(plan, links; target=5=>8)` to inspect the cheapest witness for that specific choice. The witness is `nothing` if no such order exists. This leaves the full count and costs unchanged. Budget exhaustion raises an error. Groups of runs that no link joins are searched one after the other, and a group without links is counted in closed form. Within one connected part the search has factorial worst-case cost. Use `linkretention` for expected losses without enumeration. It follows the positions of the source and does not share links among copies.

To change several lead-ins together use `linkassignment(plan, links, [5=>8,7=>2])`. This enforces **all** requested positions and rhyme links. A feasible result has the same fields as `returnassignment`. The original is a valid choice at each return. Repeating a request is harmless. If requests conflict or separate protected partners, the result is `nothing`. Invalid positions and exhausted budgets raise errors. Without links the direct count suffices. With links the default budget permits 250,000 candidate placements.

`pairorders(lines)` counts all sequences with the same first line, last line and adjacent pair counts, wherever the repeated lines stand. `A B A C C A` has two, itself and `A C C A B A`, although fixing the copies of A and C leaves only the source. The difference between this count and the one of `returnplan` is what fixing the repeated lines excludes. The count uses the number of Eulerian trails of the graph whose arcs are the passages between repeated lines, so it needs no enumeration.

`exchange(plan, a, b)` exchanges the two runs that contain positions `a` and `b`. With `offsets=[1,3]` only the first and third line of each run trade places. Such a partial exchange keeps the repeated lines, the endpoints and the label of each position, but lines that moved now meet lines that stayed. `pairchanges(plan, order)` counts the adjacent pairs of the new text that the source lacks. It is zero for every legal order. Partial exchanges serve as comparisons of the same kind and size that do change neighbours.

`keptwindow(plan, a, b)` says how much context a whole exchange keeps. It returns the largest `w` for which every window of `w` neighbouring lines occurs as often as in the source. Without `between`, every legal exchange keeps the windows of two lines. It keeps those of `w` lines exactly when the two runs agree in the `w-1` lines before them and in the `w-1` lines after them, as `p` and `q` do for `w = 3` in `X A p B Y X A q B Y`. A model that reads `w-1` lines back cannot tell such an exchange from the source. Pass `between` to name what stands between neighbouring positions, such as stanza breaks. These stay in place when lines move and belong to the windows that span them. An exchange then keeps the windows of two lines only if the labels of the plan record what stands before and after each line, as `A p A | q A` shows: without such labels `p` and `q` may trade places across the break, and the result is 1.

`linedepths(plan, a, b)` says where in the text such an exchange can matter. It pairs every line of the new text with a copy of the same line in the source: a line that moved with itself at its old position, a line behind one run with the equal line behind the other run as far as the two agree, and every other line with itself. Each line of the source is the copy of exactly one line. The depth of a line is the number of lines directly before it that equal the lines before its copy, where a line counts only if what `between` names after it agrees as well. In `A B A C A D E A` with `B` and `C` exchanged, the lines of `A C A B A D E A` have the depths `-, 1, 2, 1, 2, 1, 2, 3` and the end of the text has 4. A model that reads `k` lines back treats a line of depth `k` or more like its copy, so the cost of an exchange is a sum over the lines of smaller depth. The smallest depth is `keptwindow(plan, a, b) - 1`. The function returns `(; copy, depth)` with a last entry for the end of the text, and `nothing` as the depth of the lines before the first run, whose whole preceding text is unchanged.

`linedepths(plan, order)` does the same for any reordered text, such as a partial exchange, which breaks pairs of neighbours. The lines before the first change are their own copies. Among the others, the lines that agree furthest back are paired first. Of several pairs that agree equally far, a line and the equal line at the same position come first, then the earliest copy. No other one-to-one choice of copies gives more lines a depth of `k` or more, for any `k`, and for a whole exchange the result is that of `linedepths(plan, a, b)`. Without `between`, as many lines after the first have depth 0 as `pairchanges(plan, order)` counts. In `9 p q 9 r s 9` with `p` and `r` exchanged, these are `q` and `s`, the lines behind the two new pairs. Each is its own copy, and the depths of `9 r q 9 p s 9` are `-, 1, 0, 1, 1, 0, 1` with 2 for the end of the text. The work can grow with the square of the number of lines.

In the [English example](../examples/linked.jl), moving line 8 into position 4 requires moving its partner from position 6 to position 2. Asking at the same time for line 6 to stay where it was is impossible. Either instruction on its own is feasible.

For a separate exhaustive audit on small alphabets, run `julia --project=. benchmark/relations.jl`. It tests all equality patterns through eight positions and additional constructed cases by enumerating singleton permutations. It also checks four simultaneous requests against all 32,768 undirected graphs on six movable lines. The requests leave only two ways to fill the remaining positions, so each graph can be checked directly against both orders.
