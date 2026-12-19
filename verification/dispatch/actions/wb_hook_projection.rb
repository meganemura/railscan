require "json"
require "digest"
require "rbs"
rails,base,out=ARGV
hold=ENV.fetch("HOLD","").split(",")
pins={
 "lazy_load_hooks"=>"9b66f3cb18cecdb6e6c9a1c8d0fe39e7d7e1fba40ce9fdaeee7a3fc7e7735961",
 "configuration"=>"b45f34937ddf0a36d4c1f62d595b12847762a462b3c43e6093ca0b18b5294c39",
 "setup_and_teardown"=>"8a5b358f49f2aa0ba5fd47ac5aab73f207761f70af9c42ee6605eadb031589f9",
 "callbacks"=>"8f69f2526606cd977482a1e14956066d9c18ae535231f090c627557448b65505"
}
pins.each{|id,h|hold<<id unless Digest::SHA256.file(File.join(rails,id+".rb")).hexdigest==h}
load_deps=%w[lazy_load_hooks stable_on_load closed_registry option_types no_alias_write normal_capture]
test_deps=%w[setup_and_teardown callbacks class_descendants reverse_each stable_set_callback]
rules={
 "active_support/test_case"=>["887794fcc0bc77438c2795fba70c23a8651d1f49aa9919c22d8d5e6b0ee857c2",%w[self.setup self.teardown],test_deps,"::Array[::Class]"],
 "active_support/lazy_load_hooks"=>["5d661a4acdb6b218358fe91f5295fecea9547622db5765ce8724ecd32ef29fc7",["on_load"],load_deps,"::Array[[::Proc?, ::Hash[::Symbol, bool]]]"],
 "rails/railtie/configuration"=>["2186ff678cb4a54339086db5ef5b957b2218317b3c0180a78ff56751a092bfac",["after_initialize"],load_deps+["configuration"],"::Array[[::Proc?, ::Hash[::Symbol, bool]]]"]
}
Dir.mkdir(out)
ledger=[]
rules.each do |name,(sha,methods,deps,type)|
  text=File.read(File.join(base,name+".rbs"))
  raise name unless Digest::SHA256.hexdigest(text)==sha
  methods.each do |meth|
    missing=(deps+[meth])&hold
    ledger<<{name:,meth:,deps:,missing:,normal:missing.empty? ? type : nil,input:sha}
    next unless missing.empty?
    raise unless text.sub!(/(def #{Regexp.escape(meth)}: .* -> )untyped$/){$1+type}
  end
  RBS::Parser.parse_signature(text)
  File.write(File.join(out,File.basename(name)+".rbs"),text)
end
File.write(out+".json",JSON.pretty_generate({pins:,ledger:,verified:false,rename:false,
 requires:["every stored pair has Proc or nil and symbol-to-bool hash","no registry exposure writes",
 "loaded callbacks unwind or return normally without break","ordinary descendant arrays and traversal"]}))
