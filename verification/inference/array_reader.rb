# frozen_string_literal: true

# A nullable array may raise before entering each. Only the yield edge
# has a model input. Do not narrow storage or the reader itself.
require_relative "reader_exits" if ENV["READER_KEYS"]
require_relative "partition_inputs"
module ArrayReader
  module_function
  def reached?(positions,path,node,decl)
    loc = node.location
    hits = positions.select do |(file,start,_,name),*|
      file == path && name == node.name.to_s &&
        start.values_at("line","column") == [loc.start_line,loc.start_character_column]
    end
    hits.one? && hits.first[1..2] == ["typed",[decl]]
  end

  def entry(row,reader,positions)
    body = row[:node].body
    return unless Prism::StatementsNode === body
    call = body.body.first
    return unless Prism::CallNode === call && call.name == :each && !call.arguments && Prism::BlockNode === call.block
    recv = call.receiver
    return unless Prism::CallNode === recv && recv.name == reader && !recv.receiver && !recv.arguments && !recv.block
    return unless reached?(positions,row[:path],recv,"#{row[:key].first}##{reader}")
    block_site(row,call)
  end

  def block_site(row,call)
    params = call.block.parameters
    return unless Prism::BlockParametersNode === params && params.locals.empty? && params.parameters&.compact_child_nodes&.one?
    param = params.parameters.requireds.first
    return unless Prism::RequiredParameterNode === param && call.block.body&.body&.one?
    send = call.block.body.body.first
    return unless Prism::CallNode === send && !send.receiver && !send.block && send.arguments&.arguments&.one?
    arg = send.arguments.arguments.first
    return unless Prism::LocalVariableReadNode === arg && arg.name == param.name && arg.depth.zero?
    loc = send.location
    {path:row[:path],caller:row[:key].last,callee:send.name,start:[loc.start_line,loc.start_character_column],
     finish:[loc.end_line,loc.end_character_column]}
  end

  def solve(root,rows,spaces,fields,positions,bodies)
    state = {}
    evidence = []
    fields.each do |(owner,kind,field),type|
      next unless kind == :ivar && (match = /\A\(::Array\[(::[\w:]+)\]\)\?\z/.match(type))
      element = match[1]
      reader = field.to_s.delete_prefix("@").to_sym
      local = rows.select { _1[:key].take(2) == [owner,:instance] }
      next if local.any? { _1[:key].last == reader }
      ctor = local.find { _1[:key].last == :initialize }
      path = ctor.fetch(:path)
      classes = Prism.parse_file(File.join(root,path)).value.statements.body.grep(Prism::ClassNode)
      cls = classes.select { "::#{_1.constant_path.slice}" == owner }
      next unless cls.one? && Prism::StatementsNode === cls.first.body
      defs = cls.first.body.body.grep(Prism::CallNode).select do |n|
        n.name == :attr_reader && !n.receiver && n.arguments&.arguments&.any? { Prism::SymbolNode === _1 && _1.unescaped == reader.to_s }
      end
      next unless defs.one? && reached?(positions,path,defs.first,"::Module#attr_reader")
      space = spaces.fetch(owner.delete_prefix("::")).first
      next unless space["defined_methods"].one? { !_1["singleton"] && _1["name"] == reader.to_s && _1["parameters"] == [] }
      sites = local.filter_map { |row| entry(row,reader,positions) }
      if ENV["READER_PARTITION"] == "1"
        local.each do |row|
          points = PartitionInputs.roots(row,reader,positions)
          next if points.empty?
          sites.concat(points)
          evidence << {owner:,reader:,points:,partition:row[:body],sha:row[:sha],
            requires:"fresh arrays, standard each and <<, no binding capture or hidden mutation"}
        end
      end
      groups = ENV["READER_ROOTS"] == "1" ? [sites] : sites.map { [_1] }
      groups.each do |site|
        next if site.empty?
        inputs,edges = JobForward.solve(owner,local,space,positions,element,entry:site)
        evidence << {owner:,field:,type:,reader:,element:,site:,edges:,inputs:,sha:ctor[:sha],line:defs.first.location.start_line,
          requires:"standard reader, Array#each on normal yield only, unchanged elements and closed private dispatch"}
        if ENV["READER_KEYS"] && !inputs.empty?
          key = ReaderExits.key_fact(root,element,rows)
          domains = inputs.transform_values { |model| [model,key] }
          results,traces = ReaderExits.solve(local,positions,domains)
          evidence.last.merge!(key:,results:,traces:)
          results.each do |name,t|
            m = local.find { _1[:key].last == name }
            state[[owner,:return,name]] = t if m[:types].last == "untyped"
          end
        end
        inputs.each do |name,t|
          state[[owner,:forward,name]] = t
          m = local.find { _1[:key].last == name }
          next unless m[:types].last == "untyped"
          hits = bodies.select { _1.owner == owner && !_1.singleton && _1.name == name.to_s && _1.path == m[:path] && _1.line == m[:site].first }
          next unless hits.one? && hits.first.returns.empty?
          value = hits.first.body.to_s
          state[[owner,:return,name]] = value if %w[::Integer ::String bool].include?(value)
        end
      end
    end
    [state,evidence]
  end
end
