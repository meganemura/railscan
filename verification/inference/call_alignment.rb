# frozen_string_literal: true
require "prism"
require "digest"
require "json"

module CallAlignment
  module_function

  def position(loc,side)
    [loc.public_send("#{side}_line"),loc.public_send("#{side}_character_column")]
  end

  def index(source)
    tree = Prism.parse(source)
    raise "invalid source" unless tree.success?
    q = [[tree.value,nil]]
    locations = Hash.new { |h,k| h[k] = [] }
    q.each do |node,method|
      method = node.name if Prism::DefNode === node
      method = nil if %i[class_node module_node singleton_class_node].include?(node.type)
      node.compact_child_nodes.each { |child| q << [child,method] }
      loc = node.location
      record = lambda do |name,first,last,role|
        key = [position(first,:start),position(last,:end),name.to_s]
        locations[key] << [loc.start_offset,loc.end_offset,name.to_s,role]
      end
      case node.type
      when :when_node
        node.conditions.each_with_index do |c,i|
          record.call(:===,c.location,c.location,"case#{i}") unless Prism::SplatNode === c
        end
      when :super_node,:forwarding_super_node
        record.call(method,loc,loc,"super") if method
      when :call_operator_write_node,:call_or_write_node,:call_and_write_node,
           :index_operator_write_node,:index_or_write_node,:index_and_write_node
        indexed = !node.respond_to?(:read_name)
        last = indexed ? node.closing_loc : node.message_loc
        next unless last
        record.call(indexed ? :[] : node.read_name,loc,last,"read")
        binary = node.respond_to?(:binary_operator)
        record.call(indexed ? :[]= : node.write_name,loc,binary ? last : loc,"write")
        record.call(node.binary_operator,node.value.location,node.value.location,"operator") if binary
      end
      next unless Prism::CallNode === node
      loc = node.location
      tails = [position(loc,:end)]
      if Prism::BlockNode === node.block
        ending = node.closing_loc || node.arguments&.location || node.message_loc
        tails << position(ending,:end) if ending
      end
      tails.uniq.each do |finish|
        locations[[position(loc,:start),finish,node.name.to_s]] << [loc.start_offset,loc.end_offset,node.name.to_s]
      end
    end
    locations
  end

  def group(rows,locations)
    mapped = Hash.new { |h,k| h[k] = [] }
    held = []
    rows.each do |row|
      key = [row["start"],row["end"]].map { _1&.values_at("line","column") } << row["method_name"]
      matches = locations.fetch(key,[])
      matches.one? ? mapped[matches.first] << row : held << row
    end
    [mapped,held]
  end

  def align(source,a,b)
    locations = index(source)
    left,lh = group(a,locations)
    right,rh = group(b,locations)
    pairs = []
    (left.keys | right.keys).each do |key|
      x,y = left[key],right[key]
      if x.one? && y.one?
        pairs << [key,x.first,y.first]
      else
        lh.concat(x)
        rh.concat(y)
      end
    end
    raise "lost rows" unless [a.size,b.size] == [pairs.size+lh.size,pairs.size+rh.size]
    [pairs,lh,rh]
  end
end

if $PROGRAM_NAME == __FILE__
  root,first,second,out = ARGV
  sources = JSON.parse(File.read(File.join(root,"sources.json")))
  tables = [first,second].map do |path|
    JSON.parse(File.read(path)).fetch("files").flat_map { |f| Array(f["calls"]).map { [f.fetch("path"),_1] } }.group_by(&:first)
  end
  results = (tables.first.keys | tables.last.keys).map do |path|
    src = File.read(File.join(root,path))
    sha = Digest::SHA256.hexdigest(src)
    raise path unless sources.fetch(path) == sha
    rows = tables.map { _1.fetch(path,[]).map(&:last) }
    pairs,left,right = CallAlignment.align(src,*rows)
    {path:,sha:,pairs:,left:,right:}
  end
  pairs = results.flat_map { _1[:pairs] }
  p [pairs.size,results.sum { _1[:left].size },results.sum { _1[:right].size },
     pairs.count { |_,x,y| x["end"] != y["end"] },
     pairs.count { |_,x,y| x["kind"]=="typed" && x["method_decls"]&.any? && x["return_type"] && !x["return_type"].include?("untyped") &&
       x.values_at("kind","method_decls","return_type")==y.values_at("kind","method_decls","return_type") }]
  File.write(out,JSON.generate(results))
end
