require "digest"
require "json"
require "rbs"
base,impl,out=ARGV
sha=Digest::SHA256.file(impl).hexdigest
raise unless sha=="f25016ada10b1f9b0e55b5a896bb44289dcc8ab3aed3415c4d1ab1d3c5406d6b"
file="/abstract_controller/callbacks/class_methods.rbs"
src=File.read(base+file)
raise unless Digest::SHA256.hexdigest(src)=="ae5381a77feac23ac44f008e09424ebeae0803a87b178ae61bac76f50e37a869"
hold=ENV.fetch("HOLD","").split(",")
rules={}
%w[before_action skip_before_action].each do |name|
  deps=[name,"insert_callbacks","extract_options","array_each","no_filter_mutation"]
  rules[name]=deps
  next if hold.intersect?(deps)
  prefix="  def #{name}: "
  head=src.lines.find{|l|l.start_with?(prefix)} or raise
  original=head.delete_prefix(prefix)
  kw=name=="before_action" ? original.split(" names, ",2).last.split(") ?{",2).first : "**untyped"
  generics=name=="before_action" ? "[T] " : ""
  typed=(1..3).map do |n|
    args=Array.new(n,"::Symbol").join(", ")
    "#{generics}(#{args}, #{kw}) -> [#{args}]"
  end
  src.sub!(head){prefix+(typed+[original]).join("\n    | ")}
end
RBS::Parser.parse_signature(src)
Dir.mkdir(out)
File.write(out+"/class_methods.rbs",src)
File.write(out+".json",JSON.pretty_generate({sha:,rules:,hold:,verified:false,rename:false,
  conditions:"one to three known symbols, no block, ordinary extracted keywords, unchanged registration array and normal exit"}))
