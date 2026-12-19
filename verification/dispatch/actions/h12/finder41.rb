require "digest"
require "json"
root = ARGV.fetch(0)
file = "#{root}/app/controllers/concerns/story_finder.rb"
raise unless Digest::SHA256.file(file).hexdigest == "999c294a5b356e7e17ec07c9634d74b877aeae4facafd47025ae6817267dfb6b"
base = "tmp/pre-finder41/story_finder.rbs"
text = File.read(base)
held = ENV.fetch("HOLD", "").split(",")
required = %w[standard_story_query find_by_single find_scalar_or_array ordinary_admin stable_user array_no_id no_nonlocal_return]
rows = [
  ["short_id hit", "Story"],
  ["miss without admin", "nil"],
  ["admin miss, scalar PK", "Story or raise"],
  ["admin miss, array PK", "raise at find or story.id before return"]
]
active = !held.intersect?(required)
if active
  text.sub!("def find_story: () ?{ (?) -> untyped } -> untyped",
            "def find_story: () ?{ (?) -> untyped } -> ::Story?") or raise
end
File.write("#{root}/sig/sigfactory/story_finder.rbs", text)
File.write("#{root}/finder41-proof.json", JSON.pretty_generate({
  rows:, required:, held:, active:, pins: [base,file].map { |p| Digest::SHA256.file(p).hexdigest }
}))
