# Conditional trial only. Revert both this overlay and checker adapters together.
require "digest"
require "fileutils"
require "prism"
require "rbs"
require_relative "wb_replay_stage"
root,base,prior,out=ARGV
require_relative "wb_fts_text"
raise if File.exist?(out) || File.exist?(out+".json")
raise unless IO.popen(["git","-C",root,"rev-parse","HEAD"], &:read).strip=="45422f2d243e364d9ec69baae28eafca5f330164"
raise unless IO.popen(["git","-C",root,"status","--porcelain","--","app","db"], &:read).empty? && $?.success?
raise unless Digest::SHA256.file(base+"/facts.json").hexdigest=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
# Assumes closed application calls, stable lookup, standard SQLite FTS5 highlight,
# no loaded relation shortcut, scalar text cast and unchanged truthy local.
sites=[]
Dir.chdir(root) do
  Dir["app/**/*.rb"].each do |file|
    ast=Prism.parse_file(file)
    raise file unless ast.success?
    ast.value.breadth_first_search do |n|
      sites << [file,n.location.start_line] if Prism::CallNode===n && n.name==:unique_matching_terms
      false
    end
  end
end
raise unless sites==[[FtsText::PATH,52]]
path="leaf/searchable.rbs"
src=File.read(base+"/sig/sigfactory/"+path)
raise unless src.sub!("def unique_matching_terms: (untyped content)","def unique_matching_terms: (::String content)")
RBS::Parser.parse_signature(src)
FileUtils.cp_r(prior,out)
File.write(out+"/"+path,src)
FileUtils.cp(prior+".json",out+".json")
Dir.chdir(out) do
  sha=Digest::SHA256.hexdigest(Dir["**/*.rbs"].sort.map{|p|p+"\0"+Digest::SHA256.file(p).hexdigest}.join)
  raise unless sha==ReplayStage::IMAGES.fetch(11)
end
