# frozen_string_literal: true
require File.expand_path("verification/derive/inventory")

module DeliveryPositions
  module_function
  def declarations(dir)
    index = Hash.new { |h,k| h[k] = [] }
    Dir.glob("#{dir}/**/*.rbs").sort.each do |path|
      RBS::Parser.parse_signature(File.read(path)).last.each do |decl|
        next unless decl.respond_to?(:members)
        decl.members.each do |m|
          kind = case m
                 when RBS::AST::Members::ClassInstanceVariable then :singleton
                 when RBS::AST::Members::InstanceVariable then :instance
                 else next
                 end
          index[[decl.name.to_s,kind,m.name]] << m.type.to_s
        end
      end
    end
    index
  end

  # Lexical def inventory, including read-only and singleton storage.
  def measure(root,dir)
    result = {}
    vars = declarations(dir)
    Inventory.measure(root,dir).each do |r|
      r[:slots].times do |i|
        kind = i == r[:params].size ? :return : :arg
        key = [kind,*r[:key],r[:path],r[:site],i]
        result[key] = [r[:types]&.at(i),r[:status]]
      end
      nodes = r[:node].compact_child_nodes
      nodes.each do |n|
        next if Prism::DefNode === n || Prism::ClassNode === n || Prism::ModuleNode === n
        nodes.concat(n.compact_child_nodes)
        next unless n.class.name.start_with?("Prism::InstanceVariable")
        slot = [*r[:key].take(2),n.name]
        types = vars[slot]
        entry = result[[:ivar,*slot]] ||= [types.one? ? types.first : nil,
          types.empty? ? :missing : types.one? ? :declared : :ambiguous,[]]
        entry.last << [r[:path],n.location.start_offset,n.class.name]
      end
    end
    result
  end

  def compare(root,left,right)
    a,b = [left,right].map { measure(root,_1) }
    raise "population changed" unless a.keys == b.keys
    a.keys.group_by(&:first).transform_values do |keys|
      rows = keys.map do |k|
        x,y = [a,b].map { |map| map[k].first if map[k].first && Inventory.concrete?(map[k].first) }
        status = x ? (y ? (x == y ? :same : :changed) : :lost) : (y ? :gained : :held)
        [k,status,a[k],b[k]]
      end
      {total:keys.size,counts:rows.map { _1[1] }.tally,rows:}
    end
  end
end
puts JSON.pretty_generate(DeliveryPositions.compare(*ARGV)) if $PROGRAM_NAME == __FILE__
