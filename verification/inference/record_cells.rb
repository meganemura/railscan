# frozen_string_literal: true
require "prism"
require "rbs"
require "digest"
module RecordCells
  module_function

  # Preserve the dependency of each component, even if another component
  # is a completely open application input.
  def shape(source,name)
    tree = Prism.parse(source)
    return unless tree.success? && tree.value.statements.body.one?
    cls = tree.value.statements.body.first
    return unless Prism::ClassNode === cls && Prism::StatementsNode === cls.body
    defs = cls.body.body.grep(Prism::DefNode).select { !_1.receiver && _1.name == name }
    return unless defs.one?
    fn = defs.first
    return unless Prism::StatementsNode === fn.body && fn.body.body.one?
    args = fn.parameters
    return if args && (args.compact_child_nodes != args.requireds || !args.requireds.all? { Prism::RequiredParameterNode === _1 })
    params = args ? args.requireds.map(&:name) : []
    hash = fn.body.body.first
    return unless Prism::HashNode === hash && hash.elements.any?
    fields = {}
    hash.elements.each do |pair|
      return unless Prism::AssocNode === pair && Prism::SymbolNode === pair.key
      key = pair.key.unescaped
      return if fields.key?(key) || !key.match?(/\A[a-z_]\w*\z/)
      value = pair.value
      kind = case value
      when Prism::InstanceVariableReadNode then :field
      when Prism::LocalVariableReadNode
        return unless params.include?(value.name)
        :argument
      else return
      end
      fields[key] = [kind,value.name,value.location.start_offset]
    end
    {source:Digest::SHA256.hexdigest(source),owner:cls.constant_path.slice,name:,params:,fields:}
  end

  def signature(row,entry)
    return unless row && entry[:boot] && entry[:source] == row[:source] && entry[:closed]
    names = row[:params].each_with_index.to_h { |param,i| [param,"T#{i}"] }
    used = []
    parts = row[:fields].map do |key,(kind,name,at)|
      if kind == :argument
        type = names.fetch(name)
        used << name
      else
        proof = entry[:fields][name] or return
        return unless proof[:at] == at && proof[:boot] == entry[:boot] && proof[:all_writes] && proof[:cold]
        type = proof[:type]
        return unless %w[::Integer? ::Symbol? ::String?].include?(type)
      end
      "#{key}: #{type}"
    end
    return unless used.uniq.sort == names.keys.sort
    prefix = names.empty? ? "" : "[#{names.values.join(', ')}] "
    args = names.map { |name,t| "#{t} #{name}" }.join(", ")
    type = "#{prefix}(#{args}) ?{ (?) -> untyped } -> { #{parts.join(', ')} }"
    RBS::Parser.parse_method_type(type)
    {status: :conditional,row:,entry:,type:,requires:"fresh result, stable field witnesses including cold values, no external mutation"}
  end
end

module RecordCells
  def self.bind(source,row,raw,boot)
    return unless row[:source] == Digest::SHA256.hexdigest(source)
    parsed = RBS::Parser.parse_signature(raw).last
    return unless parsed.one? && parsed.first.name.to_s == "::#{row[:owner]}"
    fields = {}
    row[:fields].each_value do |kind,name,at|
      next unless kind == :field
      lines = raw.lines.grep(/^  #{Regexp.escape(name.to_s)}: /)
      return unless lines.one?
      type = lines.first[/^  @\w+: (::Integer|::Symbol|::String) \| nil$/,1] or return
      fields[name] = {boot:,at:,type:type+"?",all_writes:true,cold:true,declaration:lines.first.chomp}
    end
    signature(row,{boot:,source:row[:source],fields:,closed:true,rbs:Digest::SHA256.hexdigest(raw)})
  end

  def self.readers(proof,source,candidate,check)
    row = proof[:row]
    return unless row[:source] == Digest::SHA256.hexdigest(source) && check[:failed].empty?
    methods = Prism.parse(source).value.statements.body.first.body.body.grep(Prism::DefNode)
    text = candidate.dup
    evidence = []
    methods.each do |fn|
      next if fn.receiver || !fn.body.is_a?(Prism::StatementsNode) || !fn.body.body.one?
      read = fn.body.body.first
      next unless Prism::CallNode === read && !read.block && !read.safe_navigation? && read.name == :[] &&
        read.arguments&.arguments&.one? && Prism::SymbolNode === read.arguments.arguments.first
      call = read.receiver
      next unless Prism::CallNode === call && !call.receiver && !call.block && call.name == row[:name] &&
        (call.arguments&.arguments || []).size == row[:params].size
      key = read.arguments.arguments.first.unescaped
      dep = row[:fields][key] or next
      if dep.first == :argument
        arg = call.arguments.arguments[row[:params].index(dep[1])]
        type = {Prism::StringNode=>"::String",Prism::IntegerNode=>"::Integer"}[arg.class] or next
      else
        type = proof[:entry][:fields].dig(dep[1],:type) or next
      end
      next if check[:diagnostics].any? { (fn.location.start_line..fn.location.end_line).cover?(_1.first) }
      hits = check[:calls].select { _1[:line] == read.message_loc.start_line && _1[:kind].to_s == "typed" }
      next unless hits.one? { _1[:name].to_s == "[]" } && hits.one? { _1[:reached] == ["::#{row[:owner]}##{row[:name]}"] }
      body = check[:bodies].select { _1[:name].to_s == fn.name.to_s }
      expected = type.end_with?("?") ? "(#{type.delete_suffix('?')} | nil)" : type
      next unless body.one? && body.first[:body] == expected
      next unless text.sub!(/(def #{Regexp.escape(fn.name.to_s)}: .* -> )untyped$/) { $1+type }
      evidence << {method:fn.name,key:,dep:,at:read.message_loc.start_offset,type:,hits:}
    end
    RBS::Parser.parse_signature(text)
    {proof:,text:,evidence:}
  end
end
