require "tmpdir"
require "json"
require "rbconfig"
Dir.mktmpdir do |t|
  methods=[["a",[["keyrest","**"]]],["b",[["rest","*"]]],["c",[]],["d",[]],["e",[]]]
  facts={"namespaces"=>[{"name"=>"Sample","defined_methods"=>methods.map do |name,args|
    {name:name,singleton:false,parameters:args}
  end}]}
  File.write(t+"/facts",JSON.generate(facts))
  File.write(t+"/slots",methods.map do |name,args|
    ["::Sample",false,name,args.empty? ? "result" : "param:"+args.first.last,"untyped"].join("\t")
  end.join("\n"))
  File.write(t+"/sample.rbs",<<~RBS)
    class ::Sample
      include ::_One
      include ::_Two
      def a: (**String) -> void
      def b: (**String) -> void
      def d: () -> untyped
    end
    interface ::_One
      def c: () -> String
      def d: () -> String
      def e: () -> String
    end
    interface ::_Two
      def e: () -> Integer
    end
  RBS
  raise unless system(RbConfig.ruby,__dir__+"/wb_rest_audit.rb",t+"/facts",t+"/slots",t,t+"/out")
  rows=JSON.parse(File.read(t+"/out")).fetch("rows")
  raise unless rows.map{|r|r.fetch("reason")}==%w[anonymous_typed ambiguous_or_missing included_result untyped no_unique_result]
end
