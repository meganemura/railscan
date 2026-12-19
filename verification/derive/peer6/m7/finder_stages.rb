require_relative "story_finder"

# Isolated dispatch substitutions on the returned array alone.
original = Story.method(:preload)
[[], [Story.first.id]].each do |ids|
  [true, false].each do |setter|
    Story.define_singleton_method(:preload) do |*args|
      relation = original.call(*args)
      relation.define_singleton_method(:find) do |arg|
        result = super(arg)
        result.define_singleton_method(:id) { 1 }
        result.define_singleton_method(:current_vote=) { |_| nil } if setter
        result
      end
      relation
    end
    begin
      value = Probe.new(ids).find_story
      raise unless setter && Array === value
    rescue NoMethodError => e
      raise unless !setter && e.name == :current_vote= && Array === e.receiver
    end
    raise unless Array === Probe.new(ids, drop: true).find_story
  end
end
[false,true].repeated_permutation(4) do |scalar, keep, read, write|
  path = "#{ARGV.fetch(0)}/stage-#{scalar}-#{keep}-#{read}-#{write}.rbs"
  mod = RBS::Parser.parse_signature(File.read(path)).last.last
  raise unless mod.name.to_s == "::StoryFinder" && mod.members.one?
  method = mod.members.first
  narrow = scalar || (keep && (read || write))
  ty = narrow ? "::Story?" : "(::Story | ::Array[::Story] | nil)"
  raise unless method.name == :find_story && method.overloads.map { |o| o.method_type.to_s } == ["() -> #{ty}"]
end
puts "8 additional finder probes, 16 stage projections"
