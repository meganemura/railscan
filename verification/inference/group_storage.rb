# frozen_string_literal: true
require_relative "group_factory"
module GroupStorage
  module_function

  def solve(root,rows,spaces,storage,positions,state,group,models=[],join:false)
    result = {}
    evidence = []
    return [result,evidence] unless group && group[:conflicts].empty?
    writes = DefaultStorage.inventory(root)
    return [result,evidence] unless writes[:dynamic].empty?
    rows.group_by { _1[:key].first }.each do |owner,methods|
      ns = spaces[owner.delete_prefix("::")]
      next unless ns&.one?
      reject = ->(name) { ns.first.fetch("defined_methods").any? { _1["name"] == "#{name.to_s.delete_prefix('@')}=" } }
      candidates = Hash.new { |h,k| h[k] = [] }
      methods.each do |row|
        next unless row[:key][1] == :instance
        body = row[:node].body
        next unless Prism::StatementsNode === body
        body.body.each do |stmt|
          nodes = Prism::IfNode === stmt ? stmt.statements&.body : [stmt]
          Array(nodes).grep(Prism::InstanceVariableWriteNode).each do |write|
            name = write.name
            candidates[name] << [row,write] unless reject.call(name)
          end
        end
      end
      candidates.select! do |name,sites|
        sites.map { |row,w| [row[:path],w.location.start_offset] }.tally == writes[name].tally
      end
      unique = candidates.select { |_,sites| sites.one? }.transform_values(&:first)
      candidates.each do |name,sites|
        next unless join || sites.one?
        next unless storage[[owner,:instance,name]].empty?
        parts = sites.filter_map do |row,write|
          if Prism::NilNode === write.value
            next {reset:row.values_at(:key,:sha,:site),offset:write.location.start_offset}
          end

          call = write.value
          next unless CountRegion.ordinary?(call)
          next if call.arguments && !(models.any? && call.arguments.arguments.all? { |arg| Prism::InstanceVariableReadNode === arg || Prism::LocalVariableReadNode === arg })
          recv = call.receiver
          ctor_row = row
          if Prism::InstanceVariableReadNode === recv
            next if nil.respond_to?(call.name,true)
            ctor_row,assignment = unique[recv.name]
            next unless assignment
            recv = assignment.value
          end
          if CountRegion.ordinary?(recv) && recv.name == :new && !recv.arguments && Prism::ConstantReadNode === recv.receiver
            klass = "::#{recv.receiver.name}"
            site = ConstructorBranches.hit(positions,ctor_row,recv,"new","::BasicObject.new")
            next unless site && site.last == klass
          else
            klass,site = GroupFactory.resolve(recv,ctor_row,models,positions)
            next unless site
          end
          source = [klass,:return,call.name]
          origin = group[:origins].select { _1[:key] == source }
          next unless origin.one? && state[source] && state[source] == group[:claims].to_h[source]
          dispatch = ConstructorBranches.hit(positions,row,call,call.name.to_s,"#{klass}##{call.name}")
          next unless dispatch || Prism::InstanceVariableReadNode === call.receiver
          next if !dispatch && positions.any? { |(path,start,_,id),status,*| path == row[:path] && id == call.name.to_s && start.values_at("line","column") == [call.location.start_line,call.location.start_character_column] && status == "typed" }
          {site:,dispatch:,origin:origin.first,rhs:call.slice,receiver:ctor_row.values_at(:key,:sha,:site),
            writer:row.values_at(:key,:sha,:site),value:state[source],offset:write.location.start_offset}
        end
        next unless parts.size == sites.size
        alternatives = parts.filter_map { _1[:value] }.uniq.sort
        next if alternatives.empty?
        # Hash is mutable. Keep distinct instantiations as alternatives.
        type = "(#{alternatives.join(' | ')})?"
        field = [owner,:ivar,name]
        result[field] = type
        readers = []
        methods.each do |reader|
          _,kind,id = reader[:key]
          next unless kind == :instance && id != :initialize && reader[:types]&.last == "untyped"
          b = reader[:node].body
          next unless Prism::StatementsNode === b && b.body.one? && Prism::InstanceVariableReadNode === b.body.first && b.body.first.name == name
          result[[owner,:return,id]] = type
          readers << reader.values_at(:key,:sha,:site)
        end
        basis = parts.one? ? parts.first.except(:value,:offset) : {writers:parts}
        evidence << basis.merge(field:,readers:,write:writes[name],
          requires:"fresh receiver or nil; nil raises on selector; exact constructor and method dispatch, all writes visible, no alias mutation, inherited or dynamic writers; revoke on writes, dispatch or source changes")
      end
    end
    [result,evidence]
  end
end
