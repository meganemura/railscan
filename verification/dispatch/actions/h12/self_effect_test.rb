require "prism"
require_relative "self_effects"
def effects(statement,defs)
  source="class Host; def run; @x=1; #{statement}; @x.to_s; end; #{defs}; end"
  parsed=Prism.parse(source)
  raise unless parsed.success?
  body=parsed.value.statements.body.first.body.body.first.body
  SelfEffects.new(parsed.value).between(body,body.body.first.location.end_offset,body.body.last.location.start_offset,:@x)
end
[
  ["rotate","def rotate; @x='s'; end"],
  ["change","def rotate; @x='s'; end; alias change rotate"],
  ["a","def a; b; end; def b; a if false; @x=2; end"],
  ["send(:rotate)","def rotate; @x=2; end"],
  ["send(key)",""],
  ["instance_variable_set(:@x, 2)",""],
  ["remove_instance_variable(:@x)",""]
].each{|args|raise args.inspect if effects(*args)[:hits].empty?}
raise unless effects("a","def a; b; end; def b; @y=2; end")[:hits].empty?
raise unless effects("external","")[:seen].fetch(:external).empty?
puts "7 invalidations, independent write preserved, unknown target recorded"
