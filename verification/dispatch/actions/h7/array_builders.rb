require "prism"
require "json"
require "rbs"
require "digest"
def constructed(n)
  throw :unknown unless Prism::CallNode===n && n.name==:new && Prism::ConstantReadNode===n.receiver && !n.block
  [[n.receiver.name.to_s,n.location.start_offset]]
end
def elements(n)
  case n
  when Prism::StatementsNode
    elements(n.body.last)
  when Prism::IfNode
    throw :unknown unless Prism::ElseNode===n.subsequent
    elements(n.statements)+elements(n.subsequent.statements)
  when Prism::ArrayNode
    n.elements.flat_map{|e|constructed(e)}
  when Prism::CallNode
    case n.name
    when :+
      throw :unknown unless n.arguments&.arguments&.one? && !n.block
      elements(n.receiver)+elements(n.arguments.arguments.first)
    when :compact
      throw :unknown if n.arguments || n.block
      elements(n.receiver)
    when :map
      scan=n.receiver
      throw :unknown unless Prism::CallNode===scan && scan.name==:scan && !scan.block && Prism::BlockNode===n.block
      constructed(n.block.body.body.last)
    else throw :unknown
    end
  else throw :unknown
  end
end
root=ARGV.fetch(0)
proof=[]
Dir["#{root}/sig/sigfactory/*.rbs"].each do |path|
  lines=File.readlines(path)
  rows=lines.grep(/^  def \w+: .* -> ::Array\[untyped\]$/)
  rows+=lines.grep(/^  def \w+: \(\) .* -> untyped$/) if ENV["INCLUDE_UNKNOWN"]=="1"
  next if rows.empty?
  files=Dir["#{root}/app/**/#{File.basename(path,'.rbs')}.rb"]
  next unless files.one?
  source=File.read(files.first)
  tree=Prism.parse(source)
  raise path unless tree.success?
  owner=tree.value.statements.body.first
  next unless Prism::ClassNode===owner && lines.any?{|l|l.start_with?("class ::#{owner.constant_path.slice} < ")}
  owner.body.body.grep(Prism::DefNode).each do |m|
    next if m.receiver
    sig=rows.select{|l|l.start_with?("  def #{m.name}: ")}
    next unless sig.one?
    next if m.breadth_first_search{|n|[:next_node,:break_node,:return_node,:rescue_node,:ensure_node].include?(n.type) || (Prism::CallNode===n && n.call_operator_loc&.slice=="&.")}
    next unless Prism::StatementsNode===m.body
    sites=catch(:unknown){elements(m.body)}
    next unless sites && sites.map(&:first).uniq.one?
    name=sites.first.first
    facts=Dir["#{root}/sig/sigfactory/*.rbs"].filter_map do |f|
      ls=File.readlines(f)
      next unless ls.include?("class ::#{name} < ::ApplicationRecord\n")
      ls.grep(/^  def self.new: .* -> \(::#{name} & ::#{name}::_Unsaved\)$/).first
    end
    next unless facts.one? && name!=ENV["HOLD"]
    lines[lines.index(sig.first)]=sig.first.sub(/(?:untyped|::Array\[untyped\])$/,"::Array[::#{name}]")
    proof<<{owner:owner.constant_path.slice,method:m.name,sites:,fact:facts.first,source:Digest::SHA256.hexdigest(source)}
  end
  RBS::Parser.parse_signature(lines.join)
  File.write(path+".new",lines.join)
  File.rename(path+".new",path)
end
p proof.map{|r|r.values_at(:method,:sites)}
File.write("#{root}/builders.json",JSON.pretty_generate({proof:,verified:false,requires:%w[stable_constant ordinary_AR_new String_scan_without_block standard_Array_map_compact_plus no_hidden_control]}))
