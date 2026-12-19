require "json"
require "digest"
require "prism"
require "fileutils"
require "rbs"

# Backwards slice: prefix values are discarded, but explicit exits must
# never be discarded with them. Trace nested conditional tails and setters.
class TailPaths
  attr_reader :trace
  def initialize(facts,auth,hosts)
    @models = facts["models"].to_h { [_1["name"],_1] }
    @namespaces = facts["namespaces"].to_h { [_1["name"],_1] }
    @auth = auth.select do |a|
      hosts.all? { |h| h["callbacks"].any? { |cb| h["defined"][cb["method"]] == a[2] && !cb["conditional"] && !cb["only"] && cb["except"].empty? } }
    end
    @trace = []
  end

  def record(n,rule,*types)
    return if ENV["WITHOUT_RULE"] == rule
    @trace << [n.location.start_offset,rule,n.slice,types]
    types
  end

  def visit(n)
    case n
    when Prism::StatementsNode
      visit(n.body.last)
    when Prism::IfNode,Prism::UnlessNode
      a = visit(n.statements)
      other = Prism::IfNode === n ? n.subsequent : n.else_clause
      b = other ? visit(other) : record(n,"implicit_nil","nil")
      a|b if a && b
    when Prism::ElseNode
      visit(n.statements)
    when Prism::InstanceVariableWriteNode,Prism::LocalVariableWriteNode
      visit(n.value)
    when Prism::CallNode
      return if n.safe_navigation? || n.block
      args = n.arguments&.arguments || []
      if n.attribute_write? && n.name != :[]= && args.one?
        return unless record(n,"setter_rhs")
        return visit(args.first)
      end
      recv = n.receiver
      case recv
      when Prism::ConstantReadNode
        name = recv.slice
        model = @models[name]
        return if model && model["class_method_owners"].key?(n.name.to_s)
        if model && n.name == :where && args.one? && Prism::KeywordHashNode === args.first
          record(n,"where_hash","::ActiveRecord::Relation")
        elsif model && n.name == :update_counters && args.size == 2
          record(n,"counter_rows","::Integer")
        elsif n.name == :new && (ns = @namespaces[name]) && ns["kind"]=="class" &&
            ns["defined_methods"].any? { _1["name"]=="initialize" } &&
            ns["defined_methods"].none? { _1["singleton"] && _1["name"]=="new" }
          record(n,"constructor","::#{name}")
        end
      when Prism::InstanceVariableReadNode
        sources = @auth.select { _1.first==recv.name.to_s }
        return unless sources.one? && n.name==:dup && args.empty?
        @trace << sources.first
        record(n,"dup","::#{sources.first[1]}","nil")
      when Prism::CallNode
        return unless n.name==:find_by && args.any? && !recv.block && !recv.arguments && !recv.safe_navigation?
        iv = recv.receiver
        return unless Prism::InstanceVariableReadNode === iv
        sources = @auth.select { _1.first==iv.name.to_s }
        return unless sources.one?
        assoc = @models.fetch(sources.first[1])["associations"].find { _1["name"] == recv.name.to_s }
        return unless assoc && assoc["collection"] && !assoc["held"] && assoc["extensions"].empty?
        @trace << [sources.first,assoc]
        record(n,"association_find_by","::#{assoc['model']}","nil")
      end
    end
  end
end

root,prefix,saved,prior,after,dest = ARGV
raise if File.exist?(dest)
FileUtils.cp_r(prior,dest)
facts = JSON.parse(File.read("#{saved}/full/facts.json"))
controllers = facts["controllers"].to_h { [_1["name"],_1] }
auth = JSON.parse(File.read(after+".json"))["evidence"].filter_map { _1.dig("deps","origin") }.uniq
changes = JSON.parse(File.read(prefix+".json")).filter_map do |r|
  next unless r["match"] && r["old"]=="untyped" && r["hosts"].any?
  file = r["file"]
  path = "#{dest}/#{file}"
  text = File.read(File.exist?(path) ? path : "#{saved}/full/sig/sigfactory/#{file}")
  pattern = /^(  (?:private )?def #{Regexp.escape(r["name"])}: .* -> )untyped$/
  next unless text.scan(pattern).one?
  src = File.binread("#{root}/#{r['path']}")
  raise unless Digest::SHA256.hexdigest(src)==r["sha"] && facts.dig("inputs","files",r["path"])==r["sha"]
  n = Prism.parse(src).value.breadth_first_search { Prism::DefNode === _1 && _1.name_loc.start_offset == r["byte"] }
  next unless n && !n.receiver && Prism::StatementsNode === n.body
  next if n.breadth_first_search { |x| Prism::ReturnNode === x || Prism::EnsureNode === x || Prism::RescueNode === x }
  hosts = r["hosts"].map { controllers.fetch(_1) }
  next unless hosts.all? { |c| c["defined"][r["name"]]=={"path"=>r["path"],"line"=>n.location.start_line} }
  solver = TailPaths.new(facts,auth,hosts)
  types = solver.visit(n.body)
  next unless types
  type = types.one? ? types.first : "(#{types.join(' | ')})"
  text.sub!(pattern) { "#{$1}#{type}" }
  RBS::Parser.parse_signature(text)
  FileUtils.mkdir_p(File.dirname(path))
  File.write(path,text)
  r.slice("owner","name","byte","path","sha","hosts").merge(type:,trace:solver.trace)
end
p changes.map { [_1["owner"],_1["name"],_1[:type]] }
File.write(dest+".json",JSON.pretty_generate({changes:,verified:false,boot:Digest::SHA256.file("#{saved}/full/facts.json").hexdigest,
  assumptions:["indexed entries, normal exits only, ordinary construction/dup and core setter semantics, authentication covers nonnil origins",
    "no hidden rebindings or nonlocal exits; synchronous SQL row count, ordinary AR collection scopes preserve model"]}))
