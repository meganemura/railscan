raise if ENV["GLOBAL_VIEW"]=="1"
load File.join(__dir__,"view126.rb")
root = ARGV.fetch(0)
held = ENV.fetch("HOLD","").split(",")
proof = JSON.parse(File.read("#{root}/view126-proof.json"))
file = proof.fetch("file")
src = File.read("#{root}/#{file}")
args = {
 "image_tag"=>"untyped, **untyped","content_tag"=>"::Symbol, untyped, **untyped",
 "raw"=>"untyped","pluralize"=>"untyped, ::String","link_to"=>"untyped, untyped, untyped",
 "class_names"=>"untyped","number_to_human"=>"::Integer, **untyped","user_path"=>"untyped","tag_path"=>"untyped"
}
owners = JSON.parse(File.read("#{root}/owners131.json"))
facts = []
lines = []
decls = []
proof.fetch("sites").each do |name,sites|
  sites.each do |method,offset|
    deps = ["standard_view",name,"view_#{method}","no_shadow_#{name}"]
    ok = !held.intersect?(deps)
    label = "::_HostView#{offset}"
    facts << {name:,method:,offset:,deps:,ok:,label:,probe:owners[name],unknown:owners.key?(name) ? "app lookup not verified" : "route module assumed"}
    next unless ok
    lines << "#{offset}\thost:#{name}\t#{label}"
    decls << "interface #{label}\n  def #{name}: (#{args.fetch(name)}) -> ::String\nend\n"
  end
end
File.write("#{root}/sig/host129.rbs",decls.join("\n"))
File.write("#{root}/host129-proof.json",JSON.pretty_generate({facts:,file:,pin:proof["pin"],held:}))
File.write("#{root}/host.tsv",[file,*lines].join("\n")+"\n\n"+src)
File.write("#{root}/prehost.tsv",File.read("tmp/pre-host129.tsv"))
ARGV.replace([root,"prehost","host"])
load File.join(__dir__,"merge_sites.rb")
