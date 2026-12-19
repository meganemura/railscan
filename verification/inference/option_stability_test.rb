require_relative "option_stability"
require_relative "option_phase_case"
source = OptionPhaseCase::SOURCE
derive = lambda do |src,name|
  core = {standard:true,boot:"sample",id:RUBY_DESCRIPTION}
  node = Prism.parse(src).value.breadth_first_search { |n| Prism::CallNode === n && n.name == name }
  edge = {boot:"sample",sha:Digest::SHA256.hexdigest(src),start:node.location.start_offset,end:node.location.end_offset,
    targets:["Class#new","Filters#initialize","Filters##{name}"],reader:2,owner:"Filters",only_write:true,exact:true}
  OptionStability.inspect_edge(src,edge,core)
end
[:bucket,:ordering].each do |name|
  raise unless derive.call(source,name)
  ["leak(data)","other = data","data.clear","super","data[:bucket] = 'notes'","self.class.record(self)"].each do |extra|
    change = source.sub("initialize(data)","initialize(data); #{extra}")
    raise if derive.call(change,name)
  end
end
changed = source.sub('{bucket: "articles"}','external')
raise if derive.call(changed,:bucket)
raise unless derive.call(changed,:ordering)
class Twin
  def initialize(data)
    data[:bucket] = "notes"
    @bucket = data[:bucket].to_sym
  end
  attr_reader :bucket
end
raise unless Twin.new({bucket:"articles"}).bucket == :notes
