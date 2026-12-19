require "prism"
require "rbs"
require "digest"
require "tempfile"
require_relative "wb_reader_path"
require_relative "wb_chain_path"
Tempfile.create do |f|
  check=lambda do |body,type|
    f.rewind
    f.truncate(0)
    f.write("class ::A\n  def target: () -> #{type}\nend\n")
    f.flush
    src=Prism.parse("def run(x); #{body}; end")
    raise unless src.success?
    ChainPath.inspect_exit(src.value.statements.body.first,"A",{"A"=>{},"B"=>{}},f.path)
  end
  expr="self.target == x"
  raise unless check.call(expr,"(::B | nil)")[:targets]==%w[B NilClass]
  raise if check.call(expr,"(::B | ::Unknown)")
  raise if check.call(expr,"untyped")
  raise if check.call("return x if x; "+expr,"::B")
  raise unless check.call("x.tap { break 1 }","::B")[:reason]==:break_node
  raise unless check.call("x.each { next }","::B")[:reason]==:receiver_contract_missing
end
