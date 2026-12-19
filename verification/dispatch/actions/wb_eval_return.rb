require "prism"
require "json"
require "digest"
require "rbs"
source,input,out=ARGV
pins={source=>"850de3c59e39a3e457764c5ced2c3257d9487a4816d1d0c7008b2ba7ee840d84",
 input=>"c9841aee4bf2e09a36349ec45ab24e184e77437d94e90965286e8dd7ca238e82"}
pins.each{|file,h|raise file unless Digest::SHA256.file(file).hexdigest==h}
rhs=Prism.parse_file(source).value.breadth_first_search{|n|Prism::DefNode===n && n.name==:class_methods}.body.body.last
raise unless rhs.name==:module_eval && Prism::BlockArgumentNode===rhs.block
src=File.read(input)
deps=%w[owner stable_constant module_eval normal_block_exit]
if !ENV.fetch("HOLD","").split(",").intersect?(deps)
  raise unless src.sub!(/^  def class_methods: .*$/,"  def class_methods: [Result] () { (untyped) -> Result } -> Result")
end
RBS::Parser.parse_signature(src)
File.write(out,src)
File.write(out+".json",JSON.generate({pins:,requires:deps,scope:"ordinary module_eval, audited calls only, no control escape",
  assumption:"block self is ClassMethods module; signature describes only normal result transfer",verified:false,rename:false}))
