require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={
"lib/rails_ext/action_text_has_markdown.rb"=>"98f594d385c74f35579a5a56106c6b9ee9876ff50856512056b5863ab1c7d1cc",
"Gemfile.lock"=>"b8722006a1b9257352e356b0ffdbc9cffb80c65472e0ab48c9969fca98dc364c",
}
pins.each{|file,sha|pin("#{app}/#{file}",sha)}
libs={
"rails/scoping/named.rb"=>"dc4e0676461d0df8567416634f6fa82b9a2d38c8d7a927154e1a8882e3a45cd8",
"rails/relation/delegation.rb"=>"ecac12083bc8c61ac3e66898a99f5f2c30c3cb3b06afd438a7611f7fea23b00b",
"rails/code_generator.rb"=>"f619ec0ef6a8299994709ea95a3e9c1f3afd977a15d23b7aa71ee3ddff522ba4",
}
libs.each{|file,sha|pin("#{ARGV.fetch(3)}/#{file}",sha)}
a=JSON.parse(pin("#{prior}/decoded.json","1bd7fbe1b64653ba53fbc909dd53021e4318f9df806f4f06514c6dd14bf580e6"))
e,d=JSON.parse(pin("#{prior}/certificate.json","794e958de2cad45cf3233e1128d8937f6c78311abe6b61e789efb8bb815d1708"))
raise unless e==d
require "prism"
require "digest"
files=Dir.chdir(app){Dir["test/**/*.rb"].sort}
suite=Digest::SHA256.hexdigest(files.map{|f|f+"\0"+Digest::SHA256.file("#{app}/#{f}").hexdigest}.join)
raise unless suite=="98e5898c4ca1fb68ffaba3ae8fbd9cffb2b190325df7f65087a49a6879d30bf3"

def walk(n,parents=[],&visit)
  yield n,parents
  n.each_child_node{|c|walk(c,parents+[n],&visit)}
end

def each_values(parents,name)
  call=parents.reverse.find{|x| x.is_a?(Prism::CallNode) && x.name==:each &&
    x.block&.parameters&.slice=="|#{name}|"}
  raise unless call.receiver.is_a?(Prism::ArrayNode)
  call.receiver.elements
end

def classify(node)
  case node
  when Prism::StringNode, Prism::InterpolatedStringNode then "::String"
  when Prism::IntegerNode then "::Integer"
  when Prism::NilNode then "nil"
  when Prism::ArrayNode
    elems=node.elements.map{|x|classify(x)}.uniq.sort
    case elems
    when [],["::String"] then "::Array[::String]"
    when ["::Integer","::String"] then "::Array[::Integer | ::String]"
    else raise elems.inspect
    end
  else
    case node.slice
    when "REDIRECT_URI" then "::String"
    when "REDIRECT_URIS" then "::Array[::String]"
    when "@client.redirect_uris.first" then "::String"
    else raise node.slice
    end
  end
end

calls=[]
files.each do |file|
  tree=Prism.parse_file("#{app}/#{file}")
  raise file unless tree.success?
  walk(tree.value) do |node,parents|
    next unless node.is_a?(Prism::CallNode) && node.name==:serve_metadata_document
    url,kw,*extra=node.arguments.arguments
    raise unless url && extra.empty? && kw.is_a?(Prism::KeywordHashNode)
    pairs=kw.elements.flat_map do |pair|
      if pair.is_a?(Prism::AssocSplatNode)
        raise unless pair.value.slice=="metadata"
        each_values(parents,"metadata").flat_map(&:elements)
      else
        [pair]
      end
    end
    values=pairs.flat_map do |pair|
      raise unless pair.key.is_a?(Prism::SymbolNode)
      next [] if %w[code body].include?(pair.key.unescaped)
      rhs=pair.value
      vs=rhs.slice=="redirect_uris" ? each_values(parents,rhs.slice) : [rhs]
      vs.map{|x|[x.location.start_line,pair.key.unescaped,classify(x)]}
    end
    calls<<[file,node.location.start_line,values]
  end
end
raise calls.size.to_s unless calls.size==34
types=calls.flat_map{|_,_,vs|vs.map(&:last)}.uniq.sort
routes={34=>[["::Symbol"],["nil"]],241=>types.map{|t|[t]}}
rules={34=>["::Symbol?",33,1001],241=>[types.join(" | "),1002]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({
  rules:rules,pins:pins,libs:libs,suite:suite,calls:calls,routes:routes,
  premises:{1001=>"scope returns generate_relation_method: duplicate nil, fresh cached canonical symbol; pinned delegation, code generator, mutex",
    1002=>"closed test send set, Prism, stable literal each bindings, redirect constants as declared, fixture first URI exists and is String, empty arrays contextual String, no post-call incompatible writes"},
  withdrawal:"on suite, fixture, dispatch or binding change invalidate rest and downstream; body/code excluded by Ruby binding"
}))
apply_overlay(prior,out,a,e,d,rules)
require_relative "check_branch_cover"
check_branch_cover(a,routes,out)

# Recompile against the frozen evaluator, then compare the instantiated theorem
# with the exact certificate extracted from the generated RBS.
require "tmpdir"
models={"SourceExits"=>"d1bc6ae07a241b81be83e330f82800895674fbf67326550fc8151a4cdff341ac",
        "Body"=>"ec78dc55bf6d0bf16b24b5937f48d0f7409347f75eea5cb8668aa32bbf05faef",
        "DefinedField"=>"824f5f00260be60768f196fc399c0d0c4d25b045e041b3f8f337c3e88cefe704"}
Dir.mktmpdir do |tmp|
  models.each{|name,sha|File.write("#{tmp}/#{name}.lean",pin("#{ARGV.fetch(3)}/rev4/#{name}.lean",sha))}
  proofs=%w[BranchCover KeywordBound RestCover]
  proofs.each{|name|FileUtils.cp("#{__dir__}/#{name}.lean",tmp)}
  [*models.keys,*proofs].each do |name|
    log,ok=Open3.capture2e({"LEAN_PATH"=>tmp},"lean","-o","#{name}.olean","#{name}.lean",chdir:tmp)
    raise log unless ok.success? && !log.include?("sorryAx")
    if name=="RestCover"
      instance=JSON.parse(JSON.parse(log.lines.last))
      raise unless instance==JSON.parse(File.read("#{out}/cover.json")).fetch(1).values_at("paths","result")
    end
  end
end
