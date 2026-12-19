require "digest"
require "json"
require "prism"
require "rbs"
require "fileutils"

root,full,base,out = ARGV
raise if File.exist?(out)
boot = Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot == "b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
files = JSON.parse(File.read(full+"/facts.json")).dig("inputs","files")
nodes = %i[edit record_new_edit? will_change_leafable? update_and_record_edit update_without_recording_edit]
edges = []
files.each do |path,id|
  next unless path.start_with?("app/") && path.end_with?(".rb")
  raise path unless Digest::SHA256.file(root+"/"+path).hexdigest == id
  tree = Prism.parse_file(root+"/"+path)
  raise unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode === n && nodes.include?(n.name)
      edges << [path,n.location.start_line,n.name,n.receiver&.slice,id]
    end
    false
  end
end
raise edges.inspect unless edges.reject { _1.take(4)==["app/models/leafable.rb",18,:edit,nil] }.map { _1[2] }.sort == nodes.sort
# Broaden frozen app entries with every other tracked Ruby send.
paths = IO.popen(["git","-C",root,"ls-files","-z","--","*.rb"], &:read).split("\0")
raise unless $?.success? && paths.any?
extra = []
manifest = {}
(paths - files.keys.grep(/^app\//)).each do |file|
  src = File.binread(File.join(root,file))
  manifest[file] = Digest::SHA256.hexdigest(src)
  tree = Prism.parse(src)
  raise file unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode === n && nodes.include?(n.name)
      raise file unless n.name == :edit && n.receiver && !n.block
      args = n.arguments.arguments
      raise file unless args.one? && Prism::KeywordHashNode === args.first
      keys = args.first.elements.map do |arg|
        raise file unless Prism::AssocNode === arg && %w[leaf_params: leafable_params:].include?(arg.key.slice)
        raise file unless Prism::HashNode === arg.value
        arg.value.elements.each do |pair|
          raise file unless Prism::AssocNode === pair && Prism::SymbolNode === pair.key && Prism::StringNode === pair.value
        end
        [arg.key.slice,arg.value.elements.length]
      end
      extra << [file,n.location.start_line,keys]
    end
    false
  end
end
raise unless extra.size == 18
revoke = ENV.fetch("REVOKE","").split
inputs = {}
%w[pages sections pictures].each do |stem|
  file = stem+"_controller.rbs"
  sig = File.read(base+"/"+file)
  inputs[file] = Digest::SHA256.hexdigest(sig)
  revoke << stem unless sig.lines.grep(/def leafable_params: /).map { _1.chomp.split(" -> ").last } == ["::ActionController::Parameters"]
end
file = "/leaf/editable.rbs"
src = File.read(base+file)
inputs[file] = Digest::SHA256.hexdigest(src)
ledger = []
type = "(::ActionController::Parameters | ::Hash[::Symbol, ::String])"
nodes.each do |name|
  deps = %w[pages sections pictures closed dispatch] + [name.to_s]
  deps << "predicate" if name.to_s.include?("change") || name == :record_new_edit?
  deps << "update" if name.to_s.start_with?("update")
  missing = deps & revoke
  ledger << [name,deps,missing]
  next unless missing.empty?
  line = src.lines.find { _1.include?("def #{name}:") } or raise
  from,to = name == :edit ? ["leafable_params: untyped","leafable_params: "+type] : ["untyped leafable_params",type+" leafable_params"]
  raise unless line.include?(from)
  src.sub!(line,line.sub(from,to))
end
RBS::Parser.parse_signature(src)
FileUtils.cp_r(base,out)
File.write(out+file,src)
File.write(out+".json",JSON.pretty_generate({boot:,extra:,manifest:,edges:,inputs:,ledger:,verified:false,rename:false,
  assumes:["Leafable#edit is has_one association on Page, Picture or Section; closed normal controller dispatch and literal test calls only","default empty hash stays empty","params forwarded without rebinding; standard permit, reject, with_defaults"]}))
