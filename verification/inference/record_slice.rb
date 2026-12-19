# frozen_string_literal: true
# Candidate input to dispatch checks. Unknown components never become an RBS argument.
require "prism"
require "json"
require "digest"
module RecordSlice
  module_function

  def normal_string?(value)
    return true if Prism::StringNode === value || Prism::InterpolatedStringNode === value
    Prism::CallNode === value && value.name == :+ && !value.safe_navigation? &&
      !value.block && value.arguments&.arguments&.one? && normal_string?(value.receiver)
  end

  def analyze(source,path,method,closed:false)
    ast = Prism.parse(source)
    raise unless ast.success?
    nodes = [ast.value]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    sites = nodes.grep(Prism::CallNode).select { _1.name == method }
    args = sites.map do |op|
      values = op.arguments&.arguments
      next unless values&.one? && !op.block && !op.receiver
      record = values.first
      next unless Prism::KeywordHashNode === record || Prism::HashNode === record
      entries = record.elements
      next unless entries.all? { Prism::AssocNode === _1 && Prism::SymbolNode === _1.key }
      next unless entries.map { _1.key.unescaped }.uniq.size == entries.size
      entries.to_h do |pair|
        val = pair.value
        type = if normal_string?(val)
          "::String"
        elsif Prism::IntegerNode === val
          "::Integer"
        elsif Prism::NilNode === val
          "nil"
        end
        [pair.key.unescaped,{type:,span:[val.location.start_offset,val.location.end_offset]}]
      end
    end
    deps = sites.zip(args).map { |op,arg| {start:[op.location.start_line,op.location.start_character_column],span:[op.location.start_offset,op.location.end_offset],arg:} }
    result = {path:,sha:Digest::SHA256.hexdigest(source),method:,deps:,closed:,fields:{},verified:false,
      requires:"entire caller inventory incl external, all sites uniquely dispatch to same method, ordinary fresh Hash and String#+, no mutation before indexed read; invalidate on any dependency change"}
    return result if !closed || args.empty? || args.any?(&:nil?)
    args.flat_map(&:keys).uniq.each do |key|
      types = args.map { |arg| arg.key?(key) ? arg[key][:type] : "nil" }
      next if types.any?(&:nil?)
      result[:fields][key] = types.uniq.sort
    end
    result
  end
end
if $PROGRAM_NAME == __FILE__
  path,method = ARGV
  puts JSON.pretty_generate(RecordSlice.analyze(File.read(path),path,method.to_sym,closed:ENV["ASSUME_ALL_SITES"] == "1"))
end

module RecordSlice
  module_function

  def solve(root,rows,positions)
    state = {}
    proof = []
    rows.each do |row|
      owner,kind,name = row[:key]
      next unless kind == :instance && row[:types] == ["untyped","untyped"] && name != :initialize
      args = row[:node].parameters&.compact_child_nodes
      next unless args&.one? && Prism::RequiredParameterNode === args.first
      b = row[:node].body
      next unless Prism::StatementsNode === b && b.body.one?
      op = b.body.first
      next unless Prism::CallNode === op && op.name == :[] && !op.block && !op.safe_navigation? &&
        Prism::LocalVariableReadNode === op.receiver && op.receiver.name == args.first.name
      keys = op.arguments&.arguments
      next unless keys&.one? && Prism::SymbolNode === keys.first
      path = row[:path]
      source = File.read(File.join(root,path))
      summary = analyze(source,path,name,closed:true)
      sites = positions.select { _1.first.last == name.to_s }
      next unless sites.size == summary[:deps].size && sites.all? { |(p,*),k,d,_| p == path && k == "typed" && d == ["#{owner}##{name}"] }
      starts = sites.map { _1.first[1].values_at("line","column") }
      next unless starts.uniq.size == starts.size && starts.sort == summary[:deps].map { _1[:start] }.sort
      field = keys.first.unescaped
      types = summary[:fields][field]
      next unless types && (types - ["nil"]).any?
      key = [owner,:return,name]
      state[key] = types.join(" | ")
      proof << {key:,field:,summary:,sites:,read:op.location.start_offset}
    end
    [state,proof]
  end
end
