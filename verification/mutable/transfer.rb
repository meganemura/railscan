# frozen_string_literal: true
require "digest"

root = File.expand_path(ARGV.fetch(0))
base = "#{root}/verification/dispatch/late"
{
  "fixtures.rb" => "683d1fc7ad821b3dfd1aff242a79bfd0dd0a3468",
  "unit.rb" => "a81f8c1a59cc0bf4df3b2ab086895bd183449c1a",
  "paths.rb" => "4506cf0fe8ec8a41d3552fea43963544ca431071",
  "proof.rb" => "00b989424ee45b138df846287f486c522e2fee27",
  "../../../tmp/two/result_graph.rb" => "a8d1f64a386e3a8f20b3ca741d15e8d3030ed356"
}.each do |file,id|
  data = File.binread("#{base}/#{file}")
  raise file unless Digest::SHA1.hexdigest("blob #{data.bytesize}\0#{data}") == id
end
require "#{base}/fixtures"
require "#{base}/unit"

# This recorder is local to the isolated Relay and not visible to Feed.
# It does not use TracePoint. Test the original pure observers separately
# with the peer checkers.rb script.
def observe(unit,selector)
  program = unit.sub("class Ticket; end","class Ticket; def #{selector} = 1; end")
    .sub("class Feed;","class Feed; def stamp = :outside; def mark = :collision;")
    .sub("def consume(item); item; end","attr_reader :seen; def consume(item); (@seen ||= []) << item.#{selector}; end")
    .sub("Relay.new.run(Feed.new)", "r = Relay.new; r.run(Feed.new); r.seen")
  Module.new.module_eval(program)
end

puts "import Transfer\nopen Mutable Mutable.Transfer Observer"
counts = Hash.new(0)
%i[immediate delayed replay discard].each_with_index do |kind,k|
  corpus("each").each_with_index do |src,i|
    host = Late.host(kind)
    unit = ClosedUnit.render(src,host)
    proof = ClosedUnit.check(unit,premises:ClosedUnit::PREMISES)
    raise "identity" unless proof[:sha] == Digest::SHA256.hexdigest(unit)
    raise "open" if ClosedUnit.check(unit)[:keep]
    raise "substitution" if ClosedUnit.valid?(proof, unit + "nil\n",premises:ClosedUnit::PREMISES)
    before = observe(unit,:stamp)
    after = observe(unit,:mark)
    tags = exercise(src,host).map { _1 == :ticket ? ".token" : ".external" }
    raise "recording" unless before == tags.map { _1 == ".token" ? 1 : :outside }
    raise "edited" unless after == tags.map { _1 == ".token" ? 1 : :collision }
    counts[[kind,before == after]] += 1
    puts "example : final (edits #{i} #{k}) = [#{tags.join(',')}] ∧ " \
         "retain (edits #{i} #{k}) = #{proof.fetch(:keep)} ∧ #{proof.fetch(:keep)} = #{before == after} := by decide +kernel"
  end
end
warn counts.inspect
