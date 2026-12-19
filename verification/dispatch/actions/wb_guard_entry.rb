require "digest"
require "json"
require "prism"
require "rbs"
require "fileutils"

# Only use positive guards on the left spine of a short-circuit expression.
def guarded(n, arg)
  return false unless Prism::AndNode === n
  left = n.left
  return guarded(left,arg) if Prism::AndNode === left
  Prism::CallNode === left && left.name == :is_a? && !left.block &&
    Prism::LocalVariableReadNode === left.receiver && left.receiver.name == arg &&
    left.arguments&.arguments&.map(&:slice) == ["String"]
end

def entry(n, parent)
  arg = n.arguments&.arguments&.first
  return false unless !n.receiver && !n.block && n.arguments&.arguments&.one? &&
    Prism::LocalVariableReadNode === arg
  child = n
  while (outer = parent[child])
    if Prism::AndNode === outer && outer.right.equal?(child)
      write = outer.breadth_first_search do |n|
        n.type.to_s.match?(/local_variable_.*(write|target)/) && n.name == arg.name
      end
      return false if write
      return guarded(outer,arg.name)
    end
    return false unless Prism::ArgumentsNode === outer || Prism::CallNode === outer
    child = outer
  end
  false
end

def sites(tree, target)
  parents = {}
  found = []
  tree.breadth_first_search do |n|
    n.compact_child_nodes.each { |child| parents[child] = n }
    if Prism::CallNode === n && n.name == target
      found << [n.location.start_line,entry(n,parents)]
    end
    false
  end
  found
end

if ARGV.empty?
  ["x.is_a?(String) && f(x)", "x.is_a?(String) || f(x)", "y.is_a?(String) && f(x)",
   "x.is_a?(String) && (x = nil; f(x))", "x.is_a?(String) && other.f(x)",
   "x.is_a?(String) && (x = 1) && f(x)", "x.is_a?(String) && g(x = 1, f(x))"].each_with_index do |expr,i|
    raise unless sites(Prism.parse("def g(x,y); #{expr}; end").value,:f) == [[1,i.zero?]]
  end
  exit
end

root,full,base,out = ARGV
raise if File.exist?(out)
boot = Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot == "b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
files = JSON.parse(File.read(full+"/facts.json")).dig("inputs","files")
calls = {}
files.each do |path,id|
  next unless path.start_with?("app/") && path.end_with?(".rb")
  raise path unless Digest::SHA256.file(root+"/"+path).hexdigest == id
  tree = Prism.parse_file(root+"/"+path)
  raise unless tree.success?
  hits = sites(tree.value,:challenge_for)
  calls[path] = [id,hits] unless hits.empty?
end
path = "app/models/oauth/pkce.rb"
raise unless calls == {path=>[files.fetch(path),[[17,true]]]}
file = "/oauth/pkce.rbs"
src = File.read(base+file)
raise unless src.include?("extend ::Oauth::Pkce") && src.scan("def challenge_for: (untyped code_verifier)").one?
deps = ["closed app entries including extend self","stable self and String#is_a? dispatch",
        "no verifier reassignment or captured write before argument evaluation"]
updated = deps.include?(ENV["REVOKE"]) ? src : src.sub("def challenge_for: (untyped","def challenge_for: (::String")
RBS::Parser.parse_signature(updated)
FileUtils.cp_r(base,out)
File.write(out+file,updated)
File.write(out+".json",JSON.pretty_generate({boot:,calls:,deps:,candidate:"::Oauth::Pkce#challenge_for",
  prior:Digest::SHA256.hexdigest(src), applied: updated != src, verified:false, rename:false,
  holds:["unguarded request values can be arrays","unsaved challenge reader nullable"]}))
