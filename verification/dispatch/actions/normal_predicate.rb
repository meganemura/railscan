require "prism"
require "json"
require "digest"
require "rbs"
require "fileutils"

# Conditional normal exits. Truthy opaque values cannot be represented by bool.
class NormalPredicate
  BOOL = [:t,:f].freeze
  TOP = [:t,:f,:nil,:other].freeze
  CONTRACTS = %i[! == != < > <= >= nil? present? blank? any? empty? exists? include? new_record? after? before? is_a? zero? positive? negative?].freeze
  attr_reader :uses
  def initialize(revoke=[])
    @revoke = revoke
    @uses = []
  end

  def scan(n)
    return unless n
    case n
    when Prism::ReturnNode
      @returns << n
    when Prism::DefNode, Prism::RescueNode, Prism::EnsureNode, Prism::RescueModifierNode,
         Prism::RedoNode, Prism::RetryNode, Prism::YieldNode, Prism::BreakNode, Prism::NextNode
      throw :unsupported
    end
    n.compact_child_nodes.each { scan(_1) }
  end

  def values(n)
    case n
    when nil, Prism::NilNode then [:nil]
    when Prism::TrueNode then [:t]
    when Prism::FalseNode then [:f]
    when Prism::ReturnNode then []
    when Prism::StatementsNode then values(n.body.last)
    when Prism::ParenthesesNode then values(n.body)
    when Prism::ElseNode then values(n.statements)
    when Prism::CaseNode
      n.conditions.reduce(values(n.else_clause)) { |a,c| a | values(c.statements) }
    when Prism::IfNode then values(n.statements) | values(n.subsequent)
    when Prism::UnlessNode then values(n.statements) | values(n.else_clause)
    when Prism::AndNode, Prism::OrNode
      left = values(n.left)
      short = n.is_a?(Prism::AndNode) ? [:nil,:f] : [:t,:other]
      (left & short) | ((left - short).empty? ? [] : values(n.right))
    when Prism::CallNode
      if !n.receiver && !n.block && %i[raise fail].include?(n.name) && !@revoke.include?(n.name)
        @uses << [n.location.start_offset,n.name,false,"no_normal_return"]
        return []
      end
      return TOP unless CONTRACTS.include?(n.name) && !@revoke.include?(n.name)
      @uses << [n.location.start_offset,n.name,n.safe_navigation?]
      n.safe_navigation? ? BOOL + [:nil] : BOOL
    else TOP
    end
  end

  def derive(node)
    catch(:unsupported) do
      @returns = []
      scan(node.parameters)
      scan(node.body)
      exits = @returns.map do |r|
        args = r.arguments&.arguments || []
        return if args.size > 1
        [r.location.start_offset,values(args.first)]
      end
      exits << [node.end_keyword_loc&.start_offset,values(node.body)]
      all = exits.flat_map(&:last).uniq
      return unless (all - BOOL - [:nil]).empty? && !(all & BOOL).empty?
      {type:all.include?(:nil) ? "bool?" : "bool",exits:,uses:@uses}
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root, saved, out = ARGV
  raise if File.exist?(out)
  facts,results = %w[facts results].map { JSON.parse(File.read("#{saved}/full/#{_1}.json")) }
  key = ->(m) { m.values_at("owner","singleton","name") }
  unresolved = results["methods"].reject { _1["type"] }.map(&key)
  boot = facts["namespaces"].flat_map do |ns|
    ns["defined_methods"].map { ["::"+ns["name"],_1["singleton"],_1["name"]] }
  end
  defs = Hash.new { |h,k| h[k]=[] }
  Dir.glob(ENV.fetch("SOURCE_GLOB","{app,lib}/**/*.rb"),base:root).sort.each do |path|
    sha = facts.dig("inputs","files",path)
    next unless sha
    raise path unless Digest::SHA256.file("#{root}/#{path}").hexdigest == sha
    tree = Prism.parse_file("#{root}/#{path}")
    raise path unless tree.success?
    walk = lambda do |n,owner|
      case n
      when Prism::ClassNode,Prism::ModuleNode
        return unless n.constant_path.is_a?(Prism::ConstantReadNode)
        walk.call(n.body,owner+"::"+n.constant_path.slice) if n.body
      when Prism::DefNode
        return if n.receiver && !n.receiver.is_a?(Prism::SelfNode)
        defs[[owner,!!n.receiver,n.name.to_s]] << [path,sha,n]
      when Prism::CallNode
        args = n.arguments&.arguments || []
        if !n.receiver && !n.block && %i[private protected public].include?(n.name) && args.one? && args.first.is_a?(Prism::DefNode)
          walk.call(args.first,owner)
        end
      when Prism::StatementsNode,Prism::ProgramNode
        n.compact_child_nodes.each { walk.call(_1,owner) }
      end
    end
    walk.call(tree.value,"")
  end
  revoke = ENV.fetch("REVOKE","").split(",").map(&:to_sym)
  proposed = {}
  defs.each do |k,entries|
    next unless entries.one? && unresolved.include?(k) && boot.count(k)==1
    path,sha,node = entries.first
    next if path.start_with?("app/controllers/")
    proof = NormalPredicate.new(revoke).derive(node)
    proposed[k] = proof.merge(path:,sha:,byte:node.name_loc.start_offset) if proof
  end
  base = "#{saved}/full/sig/sigfactory"
  signatures = Hash.new { |h,k| h[k]=[] }
  Dir.glob("**/*.rbs",base:base).each do |file|
    RBS::Parser.parse_signature(File.read("#{base}/#{file}")).last.each do |decl|
      next unless decl.respond_to?(:members)
      decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
        k = [decl.name.to_s,m.kind==:singleton,m.name.to_s]
        signatures[k] << [file,m] if proposed.key?(k)
      end
    end
  end
  edits = []
  proposed.each do |k,proof|
    next unless signatures[k].one?
    file,m = signatures[k].first
    next unless m.overloads.one?
    ret = m.overloads.first.method_type.type.return_type
    next unless ret.to_s == "untyped"
    edits << proof.merge(key:k,file:,offset:ret.location.start_pos)
  end
  FileUtils.cp_r(base,out)
  edits.group_by { _1[:file] }.each do |file,rows|
    src = File.read("#{base}/#{file}")
    rows.sort_by { -_1[:offset] }.each do |r|
      raise unless src[r[:offset],7]=="untyped"
      src[r[:offset],7]=r[:type]
    end
    RBS::Parser.parse_signature(src)
    File.write("#{out}/#{file}",src)
  end
  File.write(out+".json",JSON.pretty_generate({verified:false,boot:Digest::SHA256.file("#{saved}/full/facts.json").hexdigest,
    assumptions:["lexical definition active and stable","recorded dispatch returns bool unless marked no_normal_return (Kernel raise or fail)","no nonlocal exits via dynamic code"],revoke:,edits:}))
  p [boot.size,unresolved.size,proposed.size,edits.size,edits.map { _1[:type] }.tally]
  edits.each { p _1.values_at(:key,:type) }
end
