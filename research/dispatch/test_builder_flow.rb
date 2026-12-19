class ExampleBuilder
  attr_reader :entries
  def initialize
    @entries=[]
  end
  def render(model,**opts)
    form(model,url:model.leaf){|record| field(record,**opts)}
  end
  def form(model,url:)
    yield model
  end
  def field(record,value:nil,**options)
    @entries << [record,value,options]
  end
end
b=ExampleBuilder.new
begin
  b.render(nil,required:true)
  raise
rescue NoMethodError => e
  raise unless e.name==:leaf && b.entries.empty?
end
model=Struct.new(:leaf).new(nil)
b.render(model,required:true)
raise unless b.entries==[[model,nil,{required:true}]]
b.render(model,**{value:42})
raise unless b.entries.last[1]==42
puts "nil blocked before yield, omitted and supplied keywords distinct"
