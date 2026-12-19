require "json"
require "prism"
require "digest"

# Necessary byte constraints on a successful selector construction.
# A wildcard may also be empty. Never use a mismatch to rule out hooks.
module Name140
  def self.fragments(node)
    case node
    when Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode
      parts = [+"".b]
      node.parts.each do |part|
        if Prism::StringNode === part
          parts.last << part.unescaped.b
        else
          parts << +"".b
        end
      end
      parts
    else
      ["".b,"".b]
    end
  end

  def self.possible?(parts,name)
    name = name.b
    return name == parts.first if parts.size==1
    return false unless name.start_with?(parts.first) && name.end_with?(parts.last)
    cursor = parts.first.bytesize
    parts[1...-1].each do |part|
      i = name.index(part,cursor)
      return false unless i
      cursor = i + part.bytesize
    end
    cursor + parts.last.bytesize <= name.bytesize
  end
end

return unless __FILE__ == $0
root,out = ARGV
pins = {}
errors = []
data = []
Dir["#{root}/*/lib/**/*.rb"].sort.each do |path|
  source = File.binread(path)
  relative = path.delete_prefix(root+"/")
  pins[relative] = Digest::SHA256.hexdigest(source)
  tree = Prism.parse_file(path)
  unless tree.success?
    errors << relative
    next
  end
  tree.value.breadth_first_search do |n|
    if Prism::CallNode === n && %i[define_method define_singleton_method alias_method].include?(n.name)
      arg = n.arguments&.arguments&.first
      unless Prism::StringNode === arg || Prism::SymbolNode === arg
        parts = Name140.fragments(arg)
        data << {file:relative,offset:n.location.start_offset,line:n.location.start_line,operation:n.name,
                 parts:parts.map { |p| p.unpack1("H*") },bounded:parts.any? { |p| !p.empty? }}
      end
    end
    false
  end
end
selectors = %w[== === != ! eql? hash to_s to_str to_a to_ary to_hash to_h to_int nil? blank? present? call each [] []=]
data.each do |row|
  parts = row[:parts].map { |p| [p].pack("H*") }
  row[:excluded] = selectors.reject { |name| Name140.possible?(parts,name) }
end
File.write(out,JSON.generate({pins:,errors:,data:,selectors:,requires:%w[ordinary_dispatch standard_ruby_interpolation direct_name no_secondary_effects]}))
p [pins.size,errors.size,data.size,data.count { |r| r[:bounded] },data.sum { |r| r[:excluded].size },data.size*selectors.size]
p data.group_by { |r| r[:operation] }.transform_values { |rs| [rs.size,rs.count { |r| r[:bounded] }] }
