require_relative "private_symbols"
def probe(extra="",decl="::Host#f")
  files = {"app.rb"=>"class Host\n def g; f(:ok); end\n private def f(x); x; end\nend\n"+extra}
  idx = [["app.rb",{"method_name"=>"f","method_decls"=>[decl],"start"=>{"line"=>2,"column"=>8}}]]
  PrivateSymbols.evidence("f","Host",files,[idx,idx])
end
raise unless probe[:type] == "(:ok)"
raise if probe("send(:f, :ok)") || probe("f(input)") || probe("f(:later)") || probe("", "::Other#f")
raise if probe('method("f")') || probe("def f(x); end")
puts "private symbol manifest OK"
