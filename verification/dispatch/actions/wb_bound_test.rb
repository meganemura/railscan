require_relative "wb_bound_graph"
raise unless BoundGraph.emit([])[:wrapper]
BoundGraph::INPUTS.each do |key|
  row=BoundGraph.emit([key])
  raise if row[:wrapper]
  raise unless !!row[:success]==(key==:implicit_nil)
  raise unless !!row[:candidate]==%i[reader_contract builder_contract implicit_nil].include?(key)
end
class EntrySample
  def item = read || build
  def read = nil
  def build = "built"
  alias snapshot item
  def call(name)
    public_send(name) if "meta_#{name}"=="meta_item"
  end
end
x=EntrySample.new
raise unless x.call(:item)=="built" && x.call(:other).nil?
def x.build = 7
raise unless x.call("item")==7 && x.method(:item).owner==EntrySample
def x.read = "present"
raise unless x.call(:item)=="present"
EntrySample.prepend(Module.new { def item = false })
raise unless x.call(:item)==false && x.snapshot=="present"
puts "#{BoundGraph::INPUTS.size} single withdrawals, reader/builder, miss, prepend and alias ok"
