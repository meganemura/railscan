require_relative "inventory"

module NilSites
  def self.each(n,&block)
    return unless n
    yield n
    n.compact_child_nodes.each { |x| each(x,&block) }
  end

  def self.literal(n)
    n.unescaped if n.is_a?(Prism::StringNode) || n.is_a?(Prism::SymbolNode)
  end

  def self.schema(file)
    p = Prism.parse_file(file)
    raise "schema parse" unless p.success?
    tables = {}
    each(p.value) do |n|
      next unless n.is_a?(Prism::CallNode) && n.name == :create_table
      table = literal(n.arguments.arguments.first) or raise "table"
      cols = tables[table] = {}
      each(n.block.body) do |c|
        next unless c.is_a?(Prism::CallNode) && c.receiver.is_a?(Prism::LocalVariableReadNode)
        next if %i[index check_constraint foreign_key].include?(c.name)
        args = c.arguments&.arguments || []
        name = literal(args.first) or raise "column"
        name += "_id" if %i[references belongs_to].include?(c.name)
        kw = args.grep(Prism::KeywordHashNode).flat_map(&:elements)
        null = kw.find { |a| literal(a.key) == "null" }
        raise "nonliteral constraint" if null && ![Prism::TrueNode,Prism::FalseNode].include?(null.value.class)
        cols[name] = {type: c.name,nn: !!(null && null.value.is_a?(Prism::FalseNode))}
      end
    end
    raise "no tables" if tables.empty?
    tables
  end

  def self.targets(n)
    args = n.arguments&.arguments || []
    if n.attribute_write? && args.last.is_a?(Prism::NilNode)
      return [n.name == :[]= ? literal(args.first) : n.name.to_s.delete_suffix("=")]
    end
    case n.name
    when :write_attribute,:_write_attribute,:update_column,:update_attribute,:update_attribute!
      return [literal(args.first)] if args[1].is_a?(Prism::NilNode)
    when :send,:public_send,:__send__
      if args.last.is_a?(Prism::NilNode)
        method = literal(args.first)
        return [method.delete_suffix("=")] if method&.end_with?("=")
        return [nil] unless method
      end
    when :update,:update!,:update_columns,:update_all,:assign_attributes,:attributes=
      return args.grep(Prism::KeywordHashNode).concat(args.grep(Prism::HashNode)).flat_map do |h|
        h.elements.grep(Prism::AssocNode).select { |a| a.value.is_a?(Prism::NilNode) }.map { |a| literal(a.key) }
      end
    end
    []
  end

  def self.scan(root)
    rows = []
    Inventory::AREAS.each do |area|
      Dir.glob("app/#{area}/**/*.rb",base: root).sort.each do |path|
        src = File.binread(File.join(root,path))
        parsed = Prism.parse(src)
        raise "parse" unless parsed.success?
        defs = []
        Inventory.walk(parsed.value) { |d,owner,side| defs << [d,owner,side] }
        each(parsed.value) do |n|
          next unless n.is_a?(Prism::CallNode)
          targets(n).each do |column|
            d,owner,side = defs.reverse.find do |node,*|
              node.location.start_offset <= n.location.start_offset && node.location.end_offset >= n.location.end_offset
            end
            receiver = n.receiver
            recv = case receiver
            when nil,Prism::SelfNode then "self"
            when Prism::LocalVariableReadNode,Prism::InstanceVariableReadNode then receiver.name.to_s
            else receiver.slice
            end
            rows << {file: path,sha: Digest::SHA256.hexdigest(src),line: n.location.start_line,
                     offset: n.location.start_offset,owner: owner,method: d&.name,singleton: side,
                     recv: recv,operation: n.name,column: column}
          end
        end
      end
    end
    rows
  end
end

if $PROGRAM_NAME == __FILE__
  root,schema,sha = ARGV
  rows = NilSites.scan(root)
  if schema
    abort "schema digest" unless Digest::SHA256.file(schema).hexdigest == sha
    tables = NilSites.schema(schema)
    rows.each do |r|
      r[:possible_tables] = tables.filter_map { |table,columns| table if columns.dig(r[:column],:nn) }
    end
  end
  puts JSON.generate(rows)
end
