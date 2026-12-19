# Preserving open inputs when projecting a helper overload

After columns.md from the repository root:

    r=tmp/r91
    d=verification/derive/peer6/m7
    ruby "$d/route_views.rb" verification/targets/writebook "$r"/{wbfacts.json,fullcols1/counts,routev2}
    bash "$d/route_validate.sh" "$r"/{envelope1,routev2}
    ruby "$d/route_read.rb" "$r"/{envelope1/libs,fullcols1/counts,routev2}
    mkdir -p "$r/routelean"
    cp "$d/RouteDomain.lean" "$r/routelean/"
    (cd "$r/routelean"; lean -o RouteDomain.olean RouteDomain.lean)
    LEAN_PATH="$r/routelean" lean --run "$d/RouteViews.lean" "$r"/routev2/{viewread,domain}.json

certificate.json e09c61b4f031c9e8bd0ae2784cde00e66720a4f35fb03c992115c4073ab8e395
viewread.json 5a1b4da479abbd1922531da399fcec74f7eaad2a7bf1fbc59ee87d3b1a44325c

Both helpers consume book_leaves_moves_url(book). Propose the Book
domain from arrangement_tag as one admissible case of book_toc_tag.
Keep the old fallback on the module and all 14 generated view copies.
Only those 15 entries change among 2138 effective method entries across
the module and view interfaces. Check all 613 authored signatures
(616 to 617 branches). Removing each copy, changing origin, reverting,
dropping fallback or reversing order fails the exact snapshot check.

RouteViews.projection applies the route and renderer assumptions to
normal calls with a Book under a separate dispatch premise per owner.
A slug may also work. No closed caller evidence, no new credit at
slot 220 and no guarantee that the fallback is sound or a consumer
will choose this branch. Withdraw on route, binding, helper, block,
lookup or renderer changes. Reuse the original cache on withdrawal.
