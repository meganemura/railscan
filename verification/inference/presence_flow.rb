# frozen_string_literal: true
require "prism"
require "digest"
require "json"
require "fileutils"

module PresenceFlow
  module_function

  def send0(n,name)
    Prism::CallNode === n && n.name == name && !n.safe_navigation? && !n.arguments && !n.block
  end

  def derive(fn,owner,signatures)
    return if fn.receiver || fn.parameters || !fn.body.is_a?(Prism::StatementsNode) || !fn.body.body.one?
    return if fn.body.breadth_first_search { |n| %i[return_node yield_node block_node break_node lambda_node rescue_node ensure_node].include?(n.type) }
    body = fn.body.body.first
    guarded = Prism::IfNode === body
    if guarded
      return if body.subsequent || !body.statements&.body&.one?
      body = body.statements.body.first
    end
    return unless Prism::OrNode === body && send0(body.left,:presence)
    input = body.left.receiver
    fallback = body.right
    deps = []
    if Prism::StringNode === fallback
      if send0(input,:parameterize)
        reader = input.receiver
        return unless Prism::CallNode === reader && !reader.receiver && send0(reader,reader.name)
        return unless %w[::String ::String?].include?(signatures[["instance",reader.name]])
        deps << ["instance",reader.name]
        rule = "String#parameterize on normal completion"
      elsif send0(input,:strip) && send0(input.receiver,:to_s)
        rule = "standard to_s and String#strip on normal completion"
      else
        return
      end
      types = ["::String"]
    elsif Prism::ArrayNode === fallback && fallback.elements.one? && Prism::SymbolNode === fallback.elements.first
      literal = fallback.elements.first.unescaped
      return unless /\A[a-z_]\w*\z/.match?(literal) && send0(input,:uniq)
      map = input.receiver
      return unless Prism::CallNode === map && map.name == :flat_map && !map.arguments && !map.safe_navigation?
      return unless Prism::BlockArgumentNode === map.block && Prism::SymbolNode === map.block.expression
      source = map.receiver
      return unless Prism::CallNode === source && !source.receiver && send0(source,source.name)
      getter = map.block.expression.unescaped.to_sym
      deps = [["singleton",source.name],["instance",getter]]
      return unless signatures[deps.first] == "::Array[::#{owner}]" && signatures[deps.last] == "::Array[::String]"
      types = ["::Array[::String]","[:#{literal}]"]
      rule = "standard flat_map with symbol dispatch, uniq preserves elements and empty presence selects the singleton tuple"
    else
      return
    end
    types << "nil" if guarded
    {type:types.one? ? types.first : "(#{types.join(' | ')})",deps:,rule:,guarded:}
  end
end

if $PROGRAM_NAME == __FILE__
  app,base,ledger,out = ARGV
  data = JSON.parse(File.read(ledger))
  raise if File.exist?(out)
  FileUtils.mkdir_p(out)
  data.fetch("sources").each do |path,sha|
    next unless %r{\Aapp/(models|controllers)/.*\.rb\z}.match?(path)
    src = File.read(File.join(app,path))
    raise path unless Digest::SHA256.hexdigest(src) == sha
    next unless src.include?(".presence")
    rel = path.sub(%r{\Aapp/(models|controllers)/},"").sub(/\.rb$/,".rbs")
    file = File.join(base,"sig/sigfactory",rel)
    next unless File.file?(file)
    text = File.read(file)
    tree = Prism.parse(src)
    raise path unless tree.success?
    tree.value.statements.body.grep(Prism::ClassNode).each do |cls|
      owner = cls.constant_path.slice.delete_prefix("::")
      next unless text.match?(/^class ::#{Regexp.escape(owner)}(?: |$)/) && Prism::StatementsNode === cls.body
      signatures = {}
      effective = text.lines.drop(1).take_while { !_1.start_with?("end") }
      if effective.include?("  include ::#{owner}::_Record\n")
        effective += text.lines.drop_while { _1.chomp != "interface ::#{owner}::_Record" }.take_while { !_1.start_with?("end") }
      end
      effective.each do |line|
        m = /^  def (self\.)?(\w+[!?]?): \(\).* -> (\S+)$/.match(line) or next
        signatures[[m[1] ? "singleton" : "instance",m[2].to_sym]] = m[3]
      end
      cls.body.body.each do |member|
        scope = Prism::SingletonClassNode === member && Prism::SelfNode === member.expression
        methods = scope && Prism::StatementsNode === member.body ? member.body.body : [member]
        methods.grep(Prism::DefNode).each do |fn|
          kind = scope ? "singleton" : "instance"
          proof = PresenceFlow.derive(fn,owner,signatures) or next
          next if kind != "singleton" && proof[:deps].any? { _1.first == "singleton" }
          prefix = scope ? "self." : ""
          lines = text.lines.grep(/^  (?:private )?def #{Regexp.escape(prefix+fn.name.to_s)}: \(\) \?\{ \(\?\) -> untyped \} -> untyped$/)
          next unless lines.one?
          next unless effective.include?(lines.first)
          old = lines.first.chomp
          fresh = old.sub(/untyped$/,proof[:type])
          text = text.sub(old,fresh)
          dst = File.join(out,rel)
          FileUtils.mkdir_p(File.dirname(dst))
          File.write(dst,text)
          edges = proof[:deps].filter_map do |k,n|
            key = [owner,k,n.to_s]
            {dispatch:key} if data["evidence"].any? { _1["key"] == key }
          end
          data["evidence"] << {key:[owner,kind,fn.name],boot:data["boot"],before:old,after:fresh,
            origin:proof.merge(path:,line:fn.location.start_line,edges:,base:Digest::SHA256.file(file).hexdigest,
              assumes:"standard presence and stable declared dispatch, no mutation during collection traversal")}
          p [owner,fn.name,proof[:type]]
        end
      end
    end
  end
  File.write(out+".json",JSON.generate(data))
end
