require "prism"
require "json"
require "digest"
require "fileutils"
require "rbs"

def collect(n,type)
  xs = []
  n.breadth_first_search { |x| xs << x if type === x; false }
  xs
end

def sends(n)
  steps = []
  while Prism::CallNode === n && n.receiver
    raise if n.safe_navigation? || n.block
    steps.unshift(n.name.to_s)
    n = n.receiver
  end
  [n,steps]
end

root,prefix,saved,prior,dest = ARGV
raise if File.exist?(dest)
FileUtils.cp_r(prior,dest)
facts = JSON.parse(File.read("#{saved}/full/facts.json"))
files = facts.dig("inputs","files")
models = facts["models"].to_h { [_1["name"],_1] }
ledger = []
JSON.parse(File.read(prefix+".json")).group_by { _1["owner"] }.each do |owner,defs|
  candidates = defs.select { _1["old"] == "::Array[untyped]" && _1["match"] }
  candidates.each do |row|
    source = File.binread("#{root}/#{row['path']}")
    raise unless Digest::SHA256.hexdigest(source) == row["sha"] && files[row["path"]] == row["sha"]
    tree = Prism.parse(source).value
    methods = collect(tree,Prism::DefNode)
    page = methods.find { _1.name_loc.start_offset == row["byte"] }
    next unless page.body.body.size == 2
    list,pair = page.body.body
    next unless Prism::LocalVariableWriteNode === list && Prism::ArrayNode === pair && pair.elements.size == 2
    arg,steps = sends(list.value)
    next unless steps.size == 5 && steps.first(2) == %w[limit offset] && steps.last == "to_a"
    raise unless arg.name == page.parameters.requireds.first.name
    first,more = pair.elements
    raise unless first.name == :first && first.receiver.slice == list.name.to_s && first.arguments.arguments.one? &&
      more.name == :> && more.receiver.slice == "#{list.name}.size" && first.arguments.slice == more.arguments.slice
    calls = collect(tree,Prism::CallNode)
    sites = calls.select { _1.name == page.name }
    next if sites.empty?
    origins = sites.map do |call|
      raise if call.receiver || call.block || call.arguments.arguments.size != 1
      start,chain = sends(call.arguments.arguments.first)
      host = nil
      case start
      when Prism::ConstantReadNode
        model = start.slice
      when Prism::InstanceVariableReadNode
        parent = methods.find { |n| n.location.start_offset < call.location.start_offset && n.location.end_offset > call.location.end_offset }
        seed = parent.body.body.grep(Prism::InstanceVariableWriteNode).find { _1.name == start.name && _1.location.end_offset < call.location.start_offset }
        if seed && seed.value.name == :find_by!
          host = seed.value.receiver.slice
        else
          auth = JSON.parse(File.read(prior+".json"))["evidence"].filter_map { _1.dig("deps","origin") }.uniq
          raise unless auth.one? && auth.first.first == start.name.to_s
          host = auth.first[1]
          c = facts["controllers"].find { _1["name"] == owner }
          raise unless c["defined"].values.include?(auth.first[2]) && c["callbacks"].any? { c["defined"][_1["method"]] == auth.first[2] && !_1["conditional"] && !_1["only"] && _1["except"].empty? }
        end
        assoc = chain.shift
        info = models.fetch(host)["associations"].find { _1["name"] == assoc }
        raise unless info && info["collection"] && !info["held"] && info["extensions"].empty?
        model = info["model"]
      else raise start.slice
      end
      raise unless (chain + steps[2,2] - models.fetch(model)["scopes"] - %w[order includes]).empty?
      {line:call.location.start_line,source:call.slice,host:,model:,chain:}
    end
    kinds = origins.map { _1[:model] }.uniq
    raise unless kinds.one?
    model = kinds.first
    hashes = origins.flat_map { [_1[:host],_1[:model]] }.compact.uniq.to_h do |name|
      path = models.fetch(name)["path"]
      raise unless files[path] == Digest::SHA256.file("#{root}/#{path}").hexdigest
      [path,files[path]]
    end
    tuple = "[::Array[::#{model}], bool]"
    path = "#{dest}/#{row['file']}"
    text = File.read(path)
    raise unless text.sub!(/^(  private def #{page.name}: .* -> )::Array\[untyped\]$/) { "#{$1}#{tuple}" }
    wrappers = methods.select { |n| n.parameters&.block && n.body.slice.include?("Rails.cache.fetch") }
    raise unless wrappers.one?
    wrap = wrappers.first
    branch = wrap.body.body.fetch(0)
    raise unless wrap.body.body.one? && branch.statements.slice == "yield"
    fallback = branch.subsequent.statements.body.last
    rescue_node = fallback.rescue_clause
    raise unless rescue_node.exceptions.map(&:slice) == ["Errno::ENOENT"] && rescue_node.statements.slice == "yield" &&
      !rescue_node.subsequent && !fallback.ensure_clause && !fallback.else_clause
    fetch = fallback.statements.body.first
    raise unless fallback.statements.body.one? && fetch.receiver.slice == "Rails.cache" && fetch.name == :fetch && fetch.block.slice == "&"
    entries = calls.select { _1.name == wrap.name }.map do |site|
      raise if site.receiver || !site.block || !site.block.body.body.one? || !sites.include?(site.block.body.body.first)
      [site.location.start_line,site.arguments.slice,site.block.body.body.first.location.start_line]
    end
    raise if entries.empty?
    unless ENV["NO_HITS"]
      raise unless text.sub!(/^(  private def #{wrap.name}: .*?\)) \?\{ \(\?\) -> untyped \} -> untyped$/) { "#{$1} { () -> #{tuple} } -> #{tuple}" }
    end
    RBS::Parser.parse_signature(text)
    File.write(path,text)
    ledger << row.slice("owner","sha","byte","path","name").merge(tuple:,origins:,steps:,hashes:,entries:,
      wrapper:wrap.name,wrapper_byte:wrap.name_loc.start_offset,key:fetch.arguments.arguments.first.slice,
      channels:["yield","miss forwarded block","ENOENT retry yield"],hit:!ENV["NO_HITS"])
  end
end
p ledger.map { [_1["owner"],_1[:origins].size,_1[:entries].size,_1[:tuple]] }
File.write(dest+".json",JSON.pretty_generate({ledger:,verified:false,boot:Digest::SHA256.file("#{saved}/full/facts.json").hexdigest,
  assumptions:["private closed entries; no external send or mutation; ordinary scopes preserve model, integer page size",
    "normalized cache keys including old writers and serializers preserve tuple shape, not identity or contents"]}))
