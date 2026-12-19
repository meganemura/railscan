# frozen_string_literal: true
require_relative "batch_cache"
src = File.read(File.join(__dir__,"batch_cache.txt"))
def match(src)
  parsed = Prism.parse(src)
  raise unless parsed.success?
  BatchCache.shape(parsed.value.statements.body.last,:@items)
end
raise unless match(src).fetch(:lookups).size == 2
[
  src.sub("@items = {}", "nil"),
  src.sub("if ids.nil?", "return if skip; if ids.nil?"),
  src.sub("@items = {}", "@items = external"),
  src.sub("def entry", "def reset; @items ||= {}; end; def entry"),
  src.sub("@items[key]", "@items.clear"),
  src.sub("@items[key]", "@items[key] = external"),
  src.sub("@items[key]", "mutate(@items)")
].each { raise _1 if match(_1) }
if ARGV.first
  klass = Prism.parse_file(ARGV.first).value.statements.body.last
  plan = BatchCache.shape(klass,:@votes)
  raise unless plan[:writes].map { _1.location.start_line }.sort == [16,21]
  raise unless plan[:lookups].map { _1.location.start_line } == [31]
end
