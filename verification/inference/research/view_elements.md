# View elements by allocation and branch

Use the pinned source subset from tx_normal.md and pagination.md plus
app/models/comment_vote_hydrator.rb (3f2a3044ea45b6fddfa2104268cf9ff0a312af67).
Run view_default_test.rb, identity_yield_test.rb and view_elements_test.rb
with COUNT_BRANCHES=1 and the source root as the argument. Run
view_elements_live.rb separately with Action View 8.1.4.1 on GEM_PATH.

The missing hash key takes the constructor default. Assuming stable
ordinary readers, this allocation reaches only the comments branch
if rendering reaches that decision. Its empty array yields nothing.
A normal story render can receive an array element from the story
producer. The empty relations never yield. The other branch can yield
a comment directly or via a wrapper storing the same collection.
Keep the mapper input nullable if its source is nullable. Separate
the repeat exception from ordinary yields. The fixture checks that
a partial with access to the collection can mutate it. No general
non-mutation guarantee is inferred from render.

These are conditional local types at one render context only. The
boot in view_elements_test is hypothetical. Do not promote the sites
to checker results, storage guarantees or global partial signatures.

Include app/views/topics/_topic.html.erb (0ba674a1f34b63f5151b4fee47bc19242f7b083b)
and app/views/comments/_comment.html.erb (ef1a420cebb72faa082e4f83cb7502703aaa9b72).
view_elements_test.rb checks required keyword locals and rejects rebinding.
There are 19 and 61 direct syntactic sends respectively. The third site
coordinate is the byte offset in compiled ERB, not in the original file.
A guarded send might never execute in this context. These are receiver
opportunities only, not resolved calls or evidence for a rename.
