require_relative "option_phase"
require_relative "option_phase_case"
source = OptionPhaseCase::SOURCE
Object.class_eval(source,__FILE__,1)
boot = RUBY_DESCRIPTION
probe = lambda do |src,name,key|
  node = Prism.parse(src).value.breadth_first_search { |n| Prism::CallNode === n && n.name == name }
  reader = Filters.instance_method(name)
  {boot:,sha:Digest::SHA256.hexdigest(src),start:node.location.start_offset,end:node.location.end_offset,
    targets:["#{Filters.method(:new).owner}#new","Filters#initialize","Filters##{name}"],
    reader:reader.source_location[1],owner:"Filters",intrinsics:true,only_write:true,exact:true,
    stable:[0,key],origin:"fixture literal hash",lookup_id:"Hash#[]"}
end
[:bucket,:ordering].zip(%w[bucket sort],[%w[articles notes],%w[age votes]]).each do |name,key,values|
  edge = probe.call(source,name,key)
  row = OptionPhase.derive(source,boot,edge) or raise
  raise unless row[:result] == values.map { ":#{_1}" }.join(" | ")
  narrow = OptionPhase.derive(source,boot,edge.merge(literal_unchanged:true))
  raise unless narrow[:result] == ":#{values.first}"
  p [name,row[:result],narrow[:result]]
  raise unless Filters.allocate.public_send(name).nil?
  %i[boot reader targets origin stable only_write exact intrinsics lookup_id].each do |field|
    raise field.inspect if OptionPhase.derive(source,boot,edge.except(field))
  end
  ["return if flag","data = other","@#{name} = 1"].each do |extra|
    src = source.sub("initialize(data)","initialize(data); #{extra}")
    raise if OptionPhase.derive(src,boot,probe.call(src,name,key))
  end
end
raise unless Filters.section == :articles && Filters.priority == :age
class ChildFilters < Filters
  attr_reader :early
  def initialize(data)
    @early = bucket
    super
  end
end
child = ChildFilters.new({})
raise unless child.early.nil? && child.bucket == :notes
input = Object.new
answers = %w[notes elsewhere]
input.define_singleton_method(:[]) { |key| answers.shift if key == :bucket }
raise unless Filters.new(input).bucket == :elsewhere
