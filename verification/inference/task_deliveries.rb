# frozen_string_literal: true
require "prism"
require_relative "task_scalars"
require "digest"
require "json"
# Source inventory only. Never execute Rake tasks or equate their
# absence from the checker population with an empty delivery set.
module TaskDeliveries
  module_function
  def inventory(root)
    Dir["#{root}/lib/tasks/**/*.{rb,rake}","#{root}/Rakefile"].sort.flat_map do |path|
      parsed = Prism.parse_file(path)
      raise "unparsed #{path}" unless parsed.success?
      rows = []
      walk(parsed.value,{},rows)
      rows.map { _1.merge(path:path.delete_prefix("#{root}/"),sha:Digest::SHA256.file(path).hexdigest) }
    end
  end

  def resolve(row,facts,sigs)
    via = row[:via]
    return unless row[:job] && via && row[:send] == :perform_later && row[:unary]
    name = via[:model]
    models = facts.fetch("models").select { _1["name"] == name }
    return unless models.size == 1
    model = models.first
    owner = "::#{name}"
    scope,*rest = via[:chain]
    return unless scope && (rest - %i[where select]).empty?
    return unless via[:projection].all? { |cols| !cols.include?(nil) && cols.include?("id") }
    signatures = sigs[[owner,:singleton,scope]]
    return unless signatures.size == 1
    m = signatures.first.last
    returns = m.overloads.map { _1.method_type.type.return_type.to_s }.uniq
    return unless returns == ["#{owner}::ActiveRecord_Relation"]
    proof = {model:owner,scope:m.location.source,domain:owner}
    return proof unless row[:project_id]
    return unless model["primary_key"] == "id"
    attrs = model["attributes"].select { _1["name"] == "id" }
    return unless attrs.size == 1 && attrs.first["reads"] == "::Integer" && attrs.first["null"] == false
    readers = sigs[[owner,:instance,:id]]
    return unless readers.size == 1 && readers.first.last.overloads.map { _1.method_type.type.return_type.to_s } == ["::Integer"]
    proof.merge(domain:"::Integer",attribute:attrs.first,reader:readers.first.last.location.source)
  end

  # Unknown values block only their own column. A spread or duplicate
  # prevents mapping the entire send to a parameter list.
  def keywords(args)
    return {} if args.size == 1
    return unless args.size == 2 && Prism::KeywordHashNode === args.last
    result = {}
    args.last.elements.each do |pair|
      return unless Prism::AssocNode === pair && Prism::SymbolNode === pair.key
      name = pair.key.unescaped
      return if result.key?(name)
      result[name] = case pair.value
                     when Prism::IntegerNode then "::Integer"
                     when Prism::StringNode then "::String"
                     when Prism::TrueNode then "true"
                     when Prism::FalseNode then "false"
                     when Prism::NilNode then "nil"
                     end
    end
    result
  end

  def merge(params,tasks,domains,incoming)
    empty = Array.new(params.size)
    return empty unless Prism::RequiredParameterNode === params.first && tasks.all? { _1[:proof] }
    keys = params.drop(1)
    return empty unless keys.all? { Prism::RequiredKeywordParameterNode === _1 || Prism::OptionalKeywordParameterNode === _1 }
    accepted = keys.map { _1.name.to_s }
    required = keys.grep(Prism::RequiredKeywordParameterNode).map { _1.name.to_s }
    return empty unless tasks.all? do |row|
      actual = row.fetch(:keywords).keys
      (actual - accepted).empty? && (required - actual).empty?
    end
    columns = [tasks.map { _1[:proof][:domain] }]
    keys.each do |key|
      name = key.name.to_s
      explicit = tasks.select { _1[:keywords].key?(name) }.map { _1[:keywords][name] }
      explicit << nil if explicit.empty? && incoming.empty?
      explicit << DeliveryKeywords.default(key.value) if Prism::OptionalKeywordParameterNode === key
      columns << explicit
    end
    columns.map.with_index do |values,i|
      values.concat(domains[i] ? domains[i].split(" | ") : [nil]) unless incoming.empty?
      next if values.empty? || values.include?(nil) || values.uniq == ["nil"]
      next "bool" if (values-%w[true false bool]).empty? && values.uniq.size > 1
      values.uniq.sort.join(" | ")
    end
  end

  def walk(node,bindings,rows,locals={})
    if Prism::StatementsNode === node
      known = locals.dup
      node.body.each do |statement|
        walk(statement,bindings,rows,known)
        if (value = TaskScalars.origin(statement))
          known.clear if value[:env_read] || known.values.any? { _1[:env_read] }
          known[statement.name] = value

        else
          known.clear
        end
      end
      return
    end
    if Prism::CallNode === node && %i[perform_later perform_now perform perform_all_later].include?(node.name)
      job = node.receiver.slice if Prism::ConstantReadNode === node.receiver
      args = node.arguments&.arguments || []
      arg = args.first
      kw = keywords(args)
      origins = {}
      if kw && Prism::KeywordHashNode === args.last
        args.last.elements.each do |pair|
          v = pair.value
          origins[pair.key.unescaped] = locals[v.name] if Prism::LocalVariableReadNode === v && locals.key?(v.name)
        end
      end

      read = Prism::CallNode === arg && arg.name == :id && !arg.arguments && !arg.block && !arg.safe_navigation?
      local = read ? arg.receiver : arg
      binding = bindings[local.name] if Prism::LocalVariableReadNode === local
      rows << {job:,send:node.name,line:node.location.start_line,argument:arg&.slice,keywords:kw,origins:,unary:!kw.nil? && !node.block,
               via:binding,project_id:read,requires:"source binding, generated model/PK and scope result, no capture or reassignment"}
    end
    if Prism::CallNode === node && node.name == :find_each && Prism::BlockNode === node.block
      block = node.block
      params = block.parameters&.parameters if Prism::BlockParametersNode === block.parameters
      if params && params.requireds.size == 1 && params.compact_child_nodes == params.requireds &&
          Prism::RequiredParameterNode === params.requireds.first && Prism::StatementsNode === block.body
        name = params.requireds.first.name
        chain = []
        projection = []
        recv = node.receiver
        while Prism::CallNode === recv && !recv.block && !recv.safe_navigation?
          if recv.name == :select
            projection << (recv.arguments&.arguments || []).map { Prism::SymbolNode === _1 ? _1.unescaped : nil }
          end
          chain << recv.name
          recv = recv.receiver
        end
        if Prism::ConstantReadNode === recv && block.body.body.size == 1
          locals = locals.reject do |key,origin|
            next false unless origin[:env_read]
            !block.parameters.locals.empty? || node.breadth_first_search do |n|
              (n.respond_to?(:name) && n.name == key && !(Prism::LocalVariableReadNode === n)) ||
                (Prism::CallNode === n && [:binding,:eval,:local_variable_set].include?(n.name))
            end
          end

          node.compact_child_nodes.each do |child|
            map = child.equal?(block) ? {name=>{model:recv.slice,chain:chain.reverse,projection:,receiver:node.receiver.slice}} : {}
            walk(child,map,rows,child.equal?(block) ? locals.except(name) : {})
          end
          return
        end
      end
    end
    node.compact_child_nodes.each { |child| walk(child,Prism::BlockNode === child ? {} : bindings,rows,Prism::BlockNode === node ? locals : {}) }
  end
end

if $PROGRAM_NAME == __FILE__
  root,out = ARGV
  rows = TaskDeliveries.inventory(root)
  File.open(out,"wx") { _1.write(JSON.pretty_generate({verified:false,rows:})) }
  p rows.map { _1.values_at(:job,:line,:argument,:via) }
end
