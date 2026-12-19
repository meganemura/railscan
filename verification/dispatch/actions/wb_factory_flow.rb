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
path = "app/models/oauth/error.rb"
src = File.read(base+"/oauth/error.rbs")
signature = Digest::SHA256.hexdigest(src)
names = src.scan(/^  def self\.(\w+): \(\?untyped description\).* -> ::Oauth::Error$/).flatten
raise unless names.uniq.size == 13
edges = names.to_h { [_1,[]] }
ctors = {}
writes = Hash.new { |h,k| h[k] = [] }
files.each do |file,id|
  next unless file.start_with?("app/") && file.end_with?(".rb")
  raise file unless Digest::SHA256.file(root+"/"+file).hexdigest == id
  tree = Prism.parse_file(root+"/"+file)
  raise unless tree.success?
  tree.value.breadth_first_search do |n|
    if file == path && Prism::InstanceVariableWriteNode === n
      writes[n.name.to_s] << [n.location.start_line,n.value.slice]
    end
    if Prism::DefNode === n && file == path && names.include?(n.name.to_s)
      call = n.body.body.fetch(0)
      raise unless n.body.body.one? && call.name == :new && !call.receiver
      key, fallback = call.arguments.arguments
      raise unless Prism::SymbolNode === key && Prism::OrNode === fallback &&
        fallback.left.slice == "description" && Prism::StringNode === fallback.right &&
        n.parameters.optionals.first.value.type == :nil_node
      ctors[n.name.to_s] = [call.location.start_line,key.unescaped]
    elsif Prism::CallNode === n && n.receiver&.slice == "Oauth::Error"
      args = n.arguments&.arguments || []
      type = case
      when args.empty? then "default"
      when args.one? && [Prism::StringNode,Prism::InterpolatedStringNode].any? { _1 === args.first } then "literal"
      when args.one? && args.first.slice == "invalid.record.errors.full_messages.to_sentence" then "sentence"
      else "unknown"
      end
      edges.fetch(n.name.to_s) << [file,id,n.location.start_line,type]
    end
    false
  end
end
raise unless ctors.keys.sort == names.sort && edges.values.none?(&:empty?)
revoke = ENV.fetch("REVOKE","").split
revoke << "writes" unless writes["@code"] == [[79,"code.to_sym"]] && writes["@description"] == [[80,"description"]]
changes = {}
unresolved = []
edges.each do |name,sites|
  kinds = sites.map(&:last).uniq
  if kinds.include?("unknown") || !(revoke & (kinds+["closed",name])).empty?
    unresolved << name
    next
  end
  next if kinds == ["default"]
  from = "def self.#{name}: (?untyped description)"
  src.sub!(from,from.sub("untyped","::String?")) or raise name
  changes[name] = kinds
end
unless (revoke & %w[closed construction]).any?
  src.sub!("untyped code,", "::Symbol code,") or raise
  if unresolved.empty? && !revoke.include?("fallback")
    src.sub!("::Symbol code, ?untyped description", "::Symbol code, ?::String? description") or raise
    changes["initialize.description"] = names
  end
  changes["initialize.code"] = ctors.keys
  unless revoke.include?("writes")
    {"code"=>"::Symbol", "description"=>"::String?"}.each do |name,type|
      next if name=="description" && !changes["initialize.description"]
      row = src.lines.grep(/^  def #{name}: /).fetch(0)
      src.sub!(row,row.sub(/ -> untyped$/, " -> "+type))
      changes["reader."+name] = ["initialize."+name,"writes"]
    end
  end
end
RBS::Parser.parse_signature(src)
FileUtils.cp_r(base,out)
File.write(out+"/oauth/error.rbs",src)
File.write(out+".json",JSON.pretty_generate({boot:,signature:,edges:,writes:,ctors:,changes:,unresolved:,revoke:,
  assumes:["closed direct factory entries, stable class and new dispatch, no reflection or external constructors",
    "errors.full_messages.to_sentence returns String on normal return",
    "direct construction must also respect Symbol and optional String, no later writes, Symbol#to_sym identity"],
  held:"only omitted arguments do not establish supplied types",verified:false,rename:false}))
p [edges.values.sum(&:size),changes.keys,unresolved]
