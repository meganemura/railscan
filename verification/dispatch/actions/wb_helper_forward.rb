require "digest"
require "json"
require "rbs"
require "fileutils"
require "prism"
root,full,base,out=ARGV
raise if File.exist?(out)
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
facts=JSON.parse(File.read(full+"/facts.json"))
path="app/controllers/concerns/authentication.rb"
sha=Digest::SHA256.file(root+"/"+path).hexdigest
raise unless sha==facts["inputs"]["files"][path] && sha=="49b593a56cb1bfe69adce50c7d749aaac76cc687db4e57b05254ae8ac5161755"
tree=Prism.parse_file(root+"/"+path)
macro=tree.value.breadth_first_search { |n| Prism::CallNode===n && n.name==:helper_method && !n.receiver }
names=macro.arguments.arguments.map { raise unless Prism::SymbolNode===_1; _1.unescaped }
ns=facts["namespaces"].to_h { [_1["name"],_1] }
host="ApplicationController"
view=host+"::HelperMethods"
raise unless ns.fetch(host)["includes"].include?("Authentication")
raise unless ns.fetch(view)["defined_methods"].map { _1["name"] }.sort==names.sort
# Overapproximate competing definitions even on unrelated receivers.
changes={}
file="application_controller/helper_methods.rbs"
src=File.read(base+"/"+file)
auth=File.read(base+"/authentication.rbs")
names.each do |name|
  owners=ns.filter_map do |k,n|
    k if (n["defined_methods"]+Array(n["generated_methods"])).any? { |m| Hash===m && !m["singleton"] && m["name"]==name }
  end
  raise owners.inspect unless owners.sort==[view,"Authentication"].sort
  row=auth.lines.select { _1.start_with?("  private def #{name}: () ") }
  raise unless row.one?
  type=row.first.strip.split(" -> ").last
  raise unless %w[bool ::ActiveSupport::StringInquirer].include?(type)
  next if ENV["REVOKE"]==name
  prefix="  def #{name}: (*untyped, **untyped) ?{ (?) -> untyped } -> "
  raise unless src.sub!(prefix+"untyped",prefix+type)
  changes[name]={owners:,type:,requires:row.first.strip}
end
RBS::Parser.parse_signature(src)
FileUtils.cp_r(base,out)
File.write(out+"/"+file,src)
File.write(out+".json",JSON.generate({boot:,sha:,site:[path,macro.location.start_line],changes:,verified:false,rename:false,
 assumptions:["Rails helper_method forwards to owning controller including private targets","no additional prepend, override or view proxy substitution","target contract valid; wrong arity raises"]}))
p changes.keys
