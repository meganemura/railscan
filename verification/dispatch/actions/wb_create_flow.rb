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
scope=JSON.parse(File.read(base+".scope.json"))
raise unless scope["boot"]==boot && scope["hold"].empty?
create=scope["edges"].select{|e|e["action"]=="create"}
raise unless create.size==3 && create.all?{|e|e["run"]==["set_book"]}
writes=[]
paths.grep(%r{^app/controllers/.*\.rb$}).each do |path|
  parsed=Prism.parse_file(root+"/"+path)
  raise unless parsed.success?
  parsed.value.breadth_first_search do |n|
    if (n.type.to_s.start_with?("instance_variable_") && n.type!=:instance_variable_read_node && %i[@leaf @book].include?(n.name)) ||
      (n.is_a?(Prism::CallNode) && n.name==:instance_variable_set)
      writes << [path,n.location.start_line,n.name]
    end
    false
  end
end
path="app/controllers/leafables_controller.rb"
raise unless writes.select{|f,_,_|f==path}==[[path,15,:@leaf]]
raise unless File.read(base+"/book.rbs").match?(/^  def press: .* -> ::Leaf$/)
raise unless File.read(base+"/positionable.rbs").match?(/^  def move_to_position: .* -> bool\?$/)
deps={leaf:%w[press create private],position:%w[press create private move],stale:%w[comparison],default:%w[human]}
live=deps.select{|_,ds|(ds & hold).empty?}.keys
result={position_new_leaf:[:position,"bool?"],stale_write?:[:stale,"bool"],default_leaf_params:[:default,"{ title: ::String }"]}
sig=File.read(base+"/leafables_controller.rbs")
result.each do |name,(key,type)|
  lines=sig.lines.grep(/^  private def #{Regexp.escape(name.to_s)}: /)
  raise unless lines.one? && lines.first.end_with?(" -> untyped\n")
  row=lines.first.dup
  row.sub!("untyped leaf","::Leaf leaf") if key==:position && live.include?(:leaf)
  row.sub!(/untyped$/,type) if live.include?(key)
  sig.sub!(lines.first,row)
end
RBS::Parser.parse_signature(sig)
raise if File.exist?(out+".json")
FileUtils.cp_r(base,out)
File.write(out+"/leafables_controller.rbs",sig)
File.write(out+".json",JSON.pretty_generate({boot:,writes:,create:,deps:,live:,hold:,verified:false,rename:false,
  sites:{leaf:[15,16,84],position:[85,86],stale:[65],default:[73]},
  assumptions:["closed private calls, stable set_book and press, ordinary positionable move or nil on skipped guard",
    "standard present? and != return booleans", "model human translation string on normal return, pages override separate"]}))
p [writes.size,live]
