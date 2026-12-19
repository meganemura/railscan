require_relative "option_alias"
require_relative "option_phase_case"

def solve(lines)
  source = OptionPhaseCase::SOURCE.sub("def self.section","def self.section(flag)").sub(/    Filters.new.*\.bucket$/,lines)
  tree = Prism.parse(source)
  raise source unless tree.success?
  tail = tree.value.breadth_first_search { |n| Prism::CallNode === n && n.name == :bucket }
  edge = {boot:"example",sha:Digest::SHA256.hexdigest(source),start:tail.location.start_offset,end:tail.location.end_offset,
    targets:["Class#new","Filters#initialize","Filters#bucket"],reader:2,owner:"Filters",only_write:true,exact:true}
  OptionAlias.solve(source,:section,edge,{boot:"example",id:RUBY_DESCRIPTION,standard:true})
end
start = 'a = Filters.new({bucket: "articles"}); b = a; '
other = 'Filters.new({bucket: "notes"})'
raise unless solve(start+"a = #{other}; b.bucket")[:type] == ":articles"
raise unless solve(start+"b = #{other}; b.bucket")[:type] == ":notes"
raise unless solve(start+"if flag; b = #{other}; end; b.bucket")[:type] == ":articles | :notes"
["a.send(:initialize, {})","unknown(a)","b = nil if flag","b = flag","a.instance_variable_set(:@bucket, :unknown)"].each do |op|
  raise op if solve(start+op+"; b.bucket")
end
Object.class_eval(OptionPhaseCase::SOURCE)
a = Filters.new({bucket:"articles"})
b = a
a.send(:initialize,{})
raise unless b.bucket == :notes
