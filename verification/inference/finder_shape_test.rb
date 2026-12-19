require_relative "finder_shape"
require "active_record"

def candidate(expr)
  tree = Prism.parse("def set_record; @record = #{expr}; end")
  raise expr unless tree.success?
  FinderShape.candidate(tree.value.statements.body.first)
end
raise unless candidate("Example.all.find(params[:id])")[:scope] == :all
["Example.find(*ids)", "Example.find(x,y)", "Example.find { true }",
 "Example.find(id: x)", "Example.find((return nil if skip; x))"].each { raise _1 if candidate(_1) }
def unary(sig)
  FinderShape.unary?(RBS::Parser.parse_method_type(sig + " -> untyped"))
end
raise unless unary("(String)") && unary("(?Integer)") && unary("(*Integer)")
raise if unary("() { () -> bool }") || unary("(String, Integer)") || unary("(id: Integer)")
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:examples) { |t| t.string :title }
class Example < ActiveRecord::Base
end
id = Example.create!(title:"one").id.to_s
[Example,Example.all].each do |receiver|
  raise unless receiver.find(id).is_a?(Example)
  raise unless receiver.find([id]).map(&:id) == [id.to_i]
  raise unless receiver.find([]) == []
  begin
    receiver.find(nil)
    raise "missing id returned normally"
  rescue ActiveRecord::RecordNotFound
  end
end
puts "scalar, singleton array, empty array and exceptional paths OK"
