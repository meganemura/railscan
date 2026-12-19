# Minimal control for a guarded later read. Calls on nil are exceptional.
def copy_path(values,params,old)
  read=-> { values.shift }
  changed=params.select{|k,v|read.call.attributes[k]!=v}
  return :without if changed.empty? || !old.call
  read.call
end
record=Struct.new(:attributes).new({})
raise unless copy_path([nil],{},->{true})==:without
raise unless copy_path([record,record],{a:1},->{true})==record
begin
  copy_path([nil,nil],{a:1},->{true})
  raise
rescue NoMethodError => e
  raise unless e.name==:attributes
end
values=[record,record]
raise unless copy_path(values,{a:1},->{values[0]=nil;true}).nil?
puts "empty, stable, exceptional and intervening write ok"
