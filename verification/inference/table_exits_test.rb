require_relative "table_exits"

def exits(lookup, table = "{ok: :yes}.freeze")
  tree = Prism.parse("class Response; MAP = #{table}; def read; MAP#{lookup}; end; end")
  raise unless tree.success?
  cls = tree.value.statements.body.first
  TableExits.derive(cls.body.body.last, cls)&.first
end
raise unless exits(".fetch(@key, :other)") == "(:other | :yes)"
raise unless exits(".fetch(@key)") == "(:yes)"
raise unless exits("[@key]") == "(:yes | nil)"
raise if exits(".fetch(@key) { 1 }") || exits(".fetch(@key, @fallback)")
raise if exits("[@key]", "{ok: :yes}") || exits("[@key]", "{**other}.freeze")
puts "table exits OK"
