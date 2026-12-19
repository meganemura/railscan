require "json"
require "prism"
require "rbs"
require "digest"
require "fileutils"
root,full,base,out=ARGV
raise if File.exist?(out)
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
raise unless IO.popen(["git","-C",root,"rev-parse","HEAD"], &:read).strip=="45422f2d243e364d9ec69baae28eafca5f330164"
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","*.rb","*.erb")
paths=IO.popen(["git","-C",root,"ls-files","-z","--","*.rb","*.erb"], &:read).split("\0")
raise unless $?.success? && !paths.empty?
hold=ENV.fetch("HOLD","").split(",")
sha="3a325c923742c0835e9de2572b73ebb91363a5fdfc9a3934f648f9a453894ca3"
file=ENV.fetch("GEM_RB","")
hold<<"gem" unless File.file?(file) && Digest::SHA256.file(file).hexdigest==sha &&
 File.read(root+"/Gemfile.lock").include?("surfguard (0.2.0)")
path="oauth/client_metadata_document"
fake="client_metadata_document_test_helper/fake_http"
raise unless File.read(base+"/"+path+".rbs").include?("open_timeout: (::ActiveSupport::Duration | ::Float)")
edges=[]
paths.grep(%r{^(app|test)/.*\.rb$}).each do |f|
  tree=Prism.parse_file(File.join(root,f))
  raise unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode===n && (%i[resolve_public_ips public_addresses download_from connections].include?(n.name) ||
       (n.name==:start && n.receiver&.slice=="http"))
      edges<<[f,n.location.start_line,n.name]
    end
    false
  end
end
p edges.map(&:last).tally
options="::String | true | ::Float | ::ActiveSupport::Duration"
record="{ host: ::String, proxy: nil, ipaddr: ::String, use_ssl: true, open_timeout: (::Float | ::ActiveSupport::Duration), read_timeout: ::ActiveSupport::Duration, write_timeout: ::ActiveSupport::Duration, ssl_timeout: ::ActiveSupport::Duration }"
unless ENV["EXACT_ROW"]=="1"
  record="::Hash[::Symbol, ::String | nil | true | ::Float | ::ActiveSupport::Duration]"
  hold<<"loop"
end
rules=[
 [path,"public_addresses","} -> untyped","} -> ::Array[::String]",%w[loop]],
 [path,"download_from","untyped address","::String address",%w[each]],
 [fake,"start","**untyped options","**(#{options}) options",%w[each options]],
 [fake,"connections","} -> untyped","} -> ::Array[#{record}]",%w[each options writes]]]
FileUtils.cp_r(base,out)
rules.each do |f,name,old,new_type,deps|
  next if hold.intersect?(deps+%w[all gem lookup])
  target=out+"/"+f+".rbs"
  text=File.read(target)
  row=text.lines.find{|l|l.include?("def #{name}:") && l.include?(old)} or raise name
  text.sub!(row,row.sub(old,new_type))
  RBS::Parser.parse_signature(text)
  File.write(target,text)
end
File.write(out+".json",JSON.pretty_generate({boot:boot,gem_sha:sha,edges:edges,rules:rules,held:hold,
 requires:{gem:"pinned map to frozen strings or frozen empty rescue",lookup:"ordinary core operations and unchanged gem methods",
 each:"closed private forwarding after nonempty guard",options:"sole call, unchanged timeout record, string host, no duplicate keys",
 writes:"initial empty array, only exact literal appends and clear, no record mutation or external writers"},
 verified:false,rename:false}))
