# frozen_string_literal: true
require_relative "record_fold"
require_relative "compound_bound"
require_relative "default_storage"
require_relative "count_region"

module FoldStorage
  module_function

  def empty?(node)
    Prism::HashNode === node && node.elements.empty?
  end

  def build(method,model,owners)
    return unless Prism::StatementsNode === method.body
    ops = method.body.body.dup
    if Prism::IfNode === ops.first
      guard = ops.shift
      return if guard.subsequent || !guard.statements&.body&.one?
      ret = guard.statements.body.first
      return unless Prism::ReturnNode === ret && ret.arguments&.arguments&.one? && empty?(ret.arguments.arguments.first)
      return if guard.predicate.breadth_first_search { |n| [:return_node,:break_node,:block_node].include?(n.type) }
    end
    return unless ops.size == 2
    return if ops.any? { |op| op.breadth_first_search { |n| Prism::ReturnNode === n } }
    bind,fold = ops
    return unless Prism::LocalVariableWriteNode === bind && Prism::CallNode === fold
    return unless RecordFold.local?(fold.receiver,bind.name)
    select = bind.value
    return unless CountRegion.ordinary?(select) && select.name == :select && select.arguments
    where = select.receiver
    return unless CountRegion.filter?(where) && !where.receiver
    cols = select.arguments.arguments
    return unless cols.all? { Prism::SymbolNode === _1 }
    projection = cols.map(&:unescaped)
    return unless owners.values_at(:where,:select) == %w[ActiveRecord::Querying ActiveRecord::QueryMethods]
    return unless projection.all? do |col|
      owners[:readers][col] == "#{model.fetch('name')}::GeneratedAttributeMethods" ||
        (col == "id" && model["primary_key"] == "id" && owners[:readers][col] == "ActiveRecord::AttributeMethods::PrimaryKey")
    end
    RecordFold.derive(fold,model,projection,owners.fetch(:fold),saved:owners.fetch(:saved,nil))
  end

  def branches(arm,name)
    return unless Prism::StatementsNode === arm
    hits = arm.body.select { Prism::InstanceVariableWriteNode === _1 && _1.name == name }
    hits.first if hits.one?
  end

  def indexed?(call,reader,proof)
    return unless CountRegion.ordinary?(call) && call.name == :[] && call.arguments&.arguments&.one?
    return unless Prism::InstanceVariableReadNode === call.receiver && call.receiver.name == proof.fetch(:field)
    param = reader.parameters&.compact_child_nodes
    return unless param&.one? && Prism::RequiredParameterNode === param.first
    RecordFold.local?(call.arguments.arguments.first,param.first.name)
  end

  def lookup(proof,reader)
    return unless proof && Prism::StatementsNode === reader.body && reader.body.body.one?
    call = reader.body.body.first
    return unless indexed?(call,reader,proof)
    hash = RBS::Parser.parse_type(proof.fetch(:post_init))
    result = CompoundBound.missing(hash.args.last) or return
    {result:,reader:Digest::SHA256.hexdigest(reader.slice),proof:,requires:"standard Hash#[] and nil default"}
  end

  # A nil receiver skips fetch entirely. Do not strip nullability from
  # either the outer lookup or a nullable record member.
  def project(proof,reader)
    return unless proof && Prism::StatementsNode === reader.body && reader.body.body.one?
    fetch = reader.body.body.first
    return unless Prism::CallNode === fetch && fetch.safe_navigation? && fetch.name == :fetch && !fetch.block
    return unless fetch.arguments&.arguments&.one?
    field = fetch.arguments.arguments.first
    return unless Prism::SymbolNode === field
    call = fetch.receiver
    return unless indexed?(call,reader,proof)
    record = RBS::Parser.parse_type(proof.fetch(:post_init)).args.last
    return unless RBS::Types::Record === record
    entry = record.all_fields[field.unescaped.to_sym]
    return unless entry
    result = CompoundBound.missing(entry.first) or return
    {result:,reader:Digest::SHA256.hexdigest(reader.slice),field:field.unescaped,proof:,
      requires:"standard Hash#[] with nil default and Hash#fetch, normal returns"}
  end

  def solve(root,path,init,name,method,model,owners,targets:)
    return unless Prism::StatementsNode === init.body
    branch = init.body.body.last
    return unless Prism::IfNode === branch && Prism::ElseNode === branch.subsequent
    left,right = [branch.statements,branch.subsequent.statements].map { branches(_1,name) }
    return unless left && right && empty?(left.value)
    return if init.breadth_first_search { |n| [:return_node,:rescue_node,:ensure_node,:block_node].include?(n.type) }
    call = right.value
    return unless CountRegion.ordinary?(call) && call.name == method.name && call.receiver&.slice == model.fetch("name")
    return unless Prism::SelfNode === method.receiver && owners[:factory] == model["name"]
    key = ["::#{model.fetch('name')}",true,method.name.to_s]
    entries = targets[key]
    return unless entries&.one?
    target = entries.first
    file = target.fetch(:path)
    return unless owners[:definition] == [file,method.location.start_line]
    return unless target[:kind] == "definition" && target[:byte] == method.name_loc.start_offset
    return unless target[:sha] == Digest::SHA256.file(File.join(root,file)).hexdigest
    [ [file,method], [path,init] ].each do |source,node|
      return unless File.binread(File.join(root,source),node.location.length,node.location.start_offset) == node.slice.b
    end
    edge = {key:,target:,caller:[path,Digest::SHA256.file(File.join(root,path)).hexdigest,call.message_loc.start_offset]}
    writes = DefaultStorage.inventory(root)
    sites = [left,right].map { [path,_1.location.start_offset] }
    return unless writes[:dynamic].empty? && writes[name] == sites
    term = build(method,model,owners) or return
    {term:,sites:,owners:,edge:,source:[init,method].map { Digest::SHA256.hexdigest(_1.slice) },
      field:name,post_init:term[:result],verified:false,
      requires:"normal construction before read, unique factory dispatch, exact projection, standard readers, no escaped aliases, inherited or external writes"}
  end
end
