require "prism"
require "json"
require "digest"
require "fileutils"
require "rbs"

# Keep truthy and falsey exits separate. RHS is evaluated only on the
# continuing side. An unsupported reachable exit blocks the entire join.
class LogicPaths
  def initialize
    @locals = {}
    @trace = []
  end
  attr_reader :trace
  def boolean
    [["true"],["false"]]
  end
  def evaluate(n)
    out = case n
    when Prism::AndNode,Prism::OrNode
      yes,no = evaluate(n.left)
      return unless yes
      if Prism::AndNode === n
        return [[],no] if yes.empty?
        a,b = evaluate(n.right)
        [a,no|b] if a
      else
        return [yes,[]] if no.empty?
        a,b = evaluate(n.right)
        [yes|a,b] if a
      end
    when Prism::LocalVariableReadNode then @locals[n.name]
    when Prism::TrueNode then [["true"],[]]
    when Prism::FalseNode then [[],["false"]]
    when Prism::NilNode then [[],["nil"]]
    when Prism::CallNode
      return unless n.receiver && !n.safe_navigation?
      case n.name
      when :!
        boolean if Prism::InstanceVariableReadNode === n.receiver
      when :all?
        boolean if n.receiver.slice == "session.keys" && n.block && !n.arguments &&
          !n.block.breadth_first_search { |x| [Prism::BreakNode,Prism::ReturnNode,Prism::LocalVariableWriteNode].include?(x.class) }
      when :empty?
        boolean if n.receiver.slice == "flash" && !n.block && !n.arguments
      when :to_s
        [["::String"],[]] if !n.block && !n.arguments && n.receiver.slice.start_with?("request.env[")
      when :==,:match
        return unless !n.block && n.arguments&.arguments&.one? && evaluate(n.receiver)==[["::String"],[]]
        arg = n.arguments.arguments.first
        if n.name == :== && Prism::StringNode === arg
          boolean
        elsif n.name == :match && Prism::RegularExpressionNode === arg
          [["::MatchData"],["nil"]]
        end
      end
    end
    @trace << [n.location.start_offset,n.type,out] if out
    out
  end
  def solve(body)
    *prefix,tail = body
    return unless Prism::AndNode === tail || Prism::OrNode === tail
    prefix.each do |n|
      return unless Prism::LocalVariableWriteNode === n
      @locals[n.name] = evaluate(n.value) or return
    end
    values = evaluate(tail)&.flatten&.uniq
    return unless values
    return "bool" if values.sort == %w[false true]
    "(#{values.join(' | ')})"
  end
end

def finder(body,models,hosts,auth)
  return unless body.one? && Prism::InstanceVariableWriteNode === body.first
  branch = body.first.value
  return unless Prism::IfNode === branch && Prism::ElseNode === branch.subsequent
  paths = [branch,branch.subsequent].map do |arm|
    return unless arm.statements.body.one?
    call = arm.statements.body.first
    return unless Prism::CallNode === call && call.name == :find_by && call.arguments && !call.block && !call.safe_navigation?
    recv = call.receiver
    if Prism::ConstantReadNode === recv
      model = recv.slice
      from = model
    elsif Prism::CallNode === recv && !recv.block && !recv.arguments && !recv.safe_navigation? && Prism::InstanceVariableReadNode === recv.receiver
      origins = auth.select { _1.first == recv.receiver.name.to_s }
      return unless origins.one?
      origin = origins.first
      return unless hosts.all? { |h| h["callbacks"].any? { |cb| !cb["conditional"] && !cb["only"] && cb["except"].empty? && h["defined"][cb["method"]] == origin[2] } }
      assoc = models.fetch(origin[1])["associations"].find { _1["name"] == recv.name.to_s }
      return unless assoc && assoc["collection"] && !assoc["held"] && assoc["extensions"].empty?
      model = assoc["model"]
      from = [origin,assoc]
    else return
    end
    return unless models[model] && !models[model]["class_method_owners"].key?("find_by")
    {model:,from:,line:call.location.start_line}
  end
  kinds = paths.map { _1[:model] }.uniq
  return unless kinds.one?
  ["::#{kinds.first}?",paths]
end

if __FILE__ == $0
  root,prefix,saved,prior,after,dest = ARGV
  raise if File.exist?(dest)
  FileUtils.cp_r(prior,dest)
  facts = JSON.parse(File.read("#{saved}/full/facts.json"))
  models = facts["models"].to_h { [_1["name"],_1] }
  controllers = facts["controllers"].to_h { [_1["name"],_1] }
  auth = JSON.parse(File.read(after+".json"))["evidence"].filter_map { _1.dig("deps","origin") }.uniq
  changes = JSON.parse(File.read(prefix+".json")).filter_map do |r|
    next unless r["match"] && r["old"] == "untyped" && r["hosts"].any?
    src = File.binread("#{root}/#{r['path']}")
    raise unless Digest::SHA256.hexdigest(src)==r["sha"] && facts.dig("inputs","files",r["path"])==r["sha"]
    n = Prism.parse(src).value.breadth_first_search { Prism::DefNode === _1 && _1.name_loc.start_offset == r["byte"] }
    next unless n && !n.receiver && !n.parameters && Prism::StatementsNode === n.body
    hosts = r["hosts"].map { controllers.fetch(_1) }
    next unless hosts.all? { |c| c["defined"][r["name"]]=={"path"=>r["path"],"line"=>n.location.start_line} }
    solver = LogicPaths.new
    type = solver.solve(n.body.body)
    if type
      deps = solver.trace
      next if hosts.any? { |h| (h["defined"].keys & %w[request session flash]).any? }
    else
      type,deps = finder(n.body.body,models,hosts,auth)
    end
    next unless type
    file = r["file"]
    path = "#{dest}/#{file}"
    text = File.read(File.exist?(path) ? path : "#{saved}/full/sig/sigfactory/#{file}")
    pattern = /^(  (?:private )?def #{Regexp.escape(r["name"])}: \(\) .* -> )untyped$/
    next unless text.scan(pattern).one?
    text.sub!(pattern) { "#{$1}#{type}" }
    RBS::Parser.parse_signature(text)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path,text)
    r.slice("owner","name","byte","path","sha","hosts").merge(type:,deps:)
  end
  p changes.map { [_1["name"],_1[:type],_1["hosts"].size] }
  File.write(dest+".json",JSON.pretty_generate({changes:,verified:false,boot:Digest::SHA256.file("#{saved}/full/facts.json").hexdigest,
    assumptions:["indexed owners only; standard request env, session keys, flash, negation and core dispatch",
      "no hidden rebindings or nonlocal exits; authenticated nonnil origins only, collection preserves model and find_by can miss"]}))
end
