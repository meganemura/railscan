require "json"
require "open3"
require_relative "helper_fixture"
def lower_iseq(m)
  raw = RubyVM::InstructionSequence.of(m)&.to_a
  return [] unless raw && raw[9]==:method && raw[10]==[] && raw[11]=={} && raw[12]==[] &&
    raw[4].values_at(:arg_size,:local_size,:stack_max)==[0,0,1]
  ins = raw.last.reject{|x|Integer===x || %i[RUBY_EVENT_LINE RUBY_EVENT_CALL RUBY_EVENT_RETURN].include?(x)}
  label = ins.size==7 && ins[4]
  return [] if label && !(Symbol===label && label.to_s.match?(/\Alabel_\d+\z/))
  ins.map do |x|
    case x
    in [:putchilledstring | :putstring, String] then "pushText"
    in [:putobject, Integer] then "pushNumber"
    in [:putobject, true] then "pushTrue"
    in [:putobject, false] then "pushFalse"
    in [:putnil] then "pushNil"
    in [:getinstancevariable, Symbol, Integer] then "readFlag"
    in [:branchunless, Symbol] if label && x.last==label then "jumpUnless"
    in [:leave] then "leave"
    in Symbol if x==label then "target"
    else return []
    end
  end
end
path,out = ARGV
_,plans = JSON.load_file(path)
names = %i[heading page_size active label]
cases = names.zip(plans).map{|name,p|[lower_iseq(HelperFixture.instance_method(name)),p]}
first = HelperFixture.instance_method(:heading)
file,line = first.source_location.take(2)
# Controlled replacement without editing the file.
HelperFixture.module_eval("def heading = 123",file,line)
replacement = HelperFixture.instance_method(:heading)
raise unless first.source_location.take(2)==replacement.source_location.take(2) &&
  first.owner==replacement.owner && first!=replacement
cases << [lower_iseq(replacement),plans.first]
cases << [cases[3].first.take(4),plans.last]
cases << [cases[3].first.map{|x|x=="pushNil" ? "pushTrue" : x},plans.last]
cases << [["pushText","pushNil","leave"],plans.first]
File.write(out,JSON.generate(cases))
log,ok = Open3.capture2e("lean","--run","#{__dir__}/LoadedView.lean",out)
puts log
raise unless ok.success? && JSON.parse(log.lines.last)==[true]*4+[false]*4
