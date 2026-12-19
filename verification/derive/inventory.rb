# frozen_string_literal: true
require "json"
require "digest"
require "prism"
require "rbs"

module Inventory
  module_function
  def walk(node, owner, rows)
    case node
    when Prism::ModuleNode, Prism::ClassNode
      raw = node.constant_path.slice
      owner = raw.start_with?("::") ? raw : "#{owner}::#{raw}"
    when Prism::ConstantWriteNode
      owner = "#{owner}::#{node.name}" if node.value.slice.start_with?("Struct.new(")
    when Prism::BlockNode
      # Owner adjustments are handled by the enclosing CallNode.
    when Prism::CallNode
      if node.block.is_a?(Prism::BlockNode)
        arg = node.arguments&.arguments&.first
        key = arg.unescaped if Prism::SymbolNode === arg
        owner = case node.name
                when :class_methods then "#{owner}::ClassMethods"
                when :scope then "#{owner}::_Scope_#{key}"
                when :has_many then "#{owner}::#{key&.split('_')&.map(&:capitalize)&.join}AssociationExtension"
                else owner
                end
      end
    when Prism::DefNode
      params = node.parameters&.compact_child_nodes || []
      rows << {key:[owner,node.receiver ? :singleton : :instance,node.name],
        site:[node.location.start_line,node.location.start_offset,node.location.end_offset],
        body:node.body&.slice, params:params.map(&:slice),
        block:!!node.parameters&.block, node:node}
    end
    node.compact_child_nodes.each { walk(_1,owner,rows) }
  end

  def sources(root)
    Dir.glob("#{root}/app/**/*.rb").sort.flat_map do |p|
      s = File.binread(p)
      ast = Prism.parse(s)
      raise p unless ast.success?
      rows = []
      walk(ast.value,"",rows)
      rows.map { _1.merge(path:p.delete_prefix("#{root}/"),sha:Digest::SHA256.hexdigest(s)) }
    end
  end

  def index(dir)
    idx = Hash.new { |h,k| h[k] = [] }
    Dir.glob("#{dir}/**/*.rbs").sort.each do |file|
      RBS::Parser.parse_signature(File.read(file)).last.each do |decl|
        next unless decl.respond_to?(:members)
        decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
          idx[[decl.name.to_s,m.kind,m.name]] << [file.delete_prefix("#{dir}/"),m]
        end
      end
    end
    idx
  end

  def measure(root,dir)
    idx = index(dir)
    src = sources(root)
    counts = src.map { _1[:key] }.tally
    src.map do |r|
      ds = idx[r[:key]]
      n = r[:params].length+1
      status = if counts.fetch(r[:key]) != 1 then :ambiguous
               elsif ds.empty? then :missing
               elsif !ds.one? || !ds[0][1].overloads.one? then :ambiguous
               end
      unless status
        file,m = ds.first
        mt = m.overloads.first.method_type
        f = mt.type
        params = [*f.required_positionals,*f.optional_positionals,f.rest_positionals,
          *f.trailing_positionals,*f.required_keywords.values,*f.optional_keywords.values,f.rest_keywords].compact
        slots = params.map(&:type)
        if r[:block]
          block = mt.block&.type
          slots << (RBS::Types::Proc.new(location:nil,type:block,block:nil) if block.is_a?(RBS::Types::Function))
        end
        slots << f.return_type
        if slots.length == n
          types = slots.map { _1&.to_s || "untyped" }
          typed = types.count { concrete?(_1) }
          status = typed == n ? :full : typed > 0 ? :partial : :none
          r.merge!(file:file,decl:m.location.source,types:types,typed:typed,member:m)
        else
          status = :ambiguous
        end
      end
      r.merge(status:status,slots:n)
    end
  end

  def concrete?(type)
    !type.match?(/\b(untyped|void|top|bot)\b|\(\?\)/)
  end

  def summary(rows)
    {methods:rows.length,coverage:rows.map { _1.fetch(:status) }.tally,
     slots:rows.sum { _1.fetch(:slots) },typed:rows.sum { _1.fetch(:typed,0) }}
  end
end
if $PROGRAM_NAME == __FILE__
  rows = Inventory.measure(ARGV[0],ARGV[1])
  warn Inventory.summary(rows).inspect
  puts JSON.pretty_generate(rows.map { _1.except(:node,:member) })
end
