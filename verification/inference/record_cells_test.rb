require_relative "record_cells"
s = "class Holder; def build(value); {payload: value, index: @index}; end; end"
row = RecordCells.shape(s,:build)
raw = "class ::Holder\n  @index: ::Integer | nil\nend\n"
raise unless RecordCells.bind(s,row,raw,"boot")[:type].end_with?("{ payload: T0, index: ::Integer? }")
raise if RecordCells.bind(s,row,raw.sub(" | nil",""),"boot")
raise if RecordCells.bind(s,row,raw,nil)
raise if RecordCells.bind(s+" ",row,raw,"boot")
raise if RecordCells.shape(s.sub("index: @index","payload: @index"),:build)
raise if RecordCells.shape(s.sub("index: @index","**value"),:build)
raise if RecordCells.shape(s.sub("payload: value","payload: change(value)"),:build)
if ARGV.first
  src = File.read(ARGV.first)
  shape = RecordCells.shape(src,:to_param)
  raise unless shape[:fields].keys == %w[q what order page]
  raise if RecordCells.bind(src,shape,"class ::Search\n  @what: ::Symbol | nil\n  @order: ::Symbol | nil\n  @page: ::Integer | nil\nend\n","hypothetical")
  p shape
end
