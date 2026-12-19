# frozen_string_literal: true
require_relative "aligned_exit"

module BooleanChain
  module_function
  def terms(n)
    Prism::AndNode === n ? terms(n.left)+terms(n.right) : [n]
  end

  def infer(fn,regexps)
    return unless Prism::StatementsNode === fn.body && fn.body.body.one?
    nodes = terms(fn.body.body.first)
    last = nodes.last
    return unless Prism::CallNode === last && last.receiver&.slice=="ActiveSupport::SecurityUtils" &&
      last.name==:secure_compare && last.arguments&.arguments&.size==2 && !last.safe_navigation? && !last.block
    return if fn.breadth_first_search { |x| %i[return_node block_node yield_node local_variable_write_node].include?(x.type) }
    strings = []
    nodes[0...-1].each do |n|
      return unless Prism::CallNode === n && n.receiver && !n.safe_navigation? && !n.block
      case n.name
      when :present?
        return if n.arguments
      when :is_a?
        return unless Prism::LocalVariableReadNode === n.receiver && n.arguments&.slice=="String"
        strings << n.receiver.name
      when :match?
        return unless Prism::LocalVariableReadNode === n.receiver && strings.include?(n.receiver.name) &&
          regexps.include?(n.arguments&.slice)
      else
        return
      end
    end
    nodes.map { [_1.location.start_offset,_1.slice] }
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,out = ARGV
  raise if File.exist?(out)
  data = JSON.parse(File.read(ledger))
  data["sources"].each do |path,sha|
    next unless path.start_with?("app/models/") && path.end_with?(".rb")
    src = File.read(File.join(app,path))
    next unless src.include?("secure_compare")
    raise unless Digest::SHA256.hexdigest(src)==sha
    t = Prism.parse(src)
    raise unless t.success?
    scopes = t.value.statements.body.select { |n| Prism::ClassNode === n || Prism::ModuleNode === n }
    next unless scopes.one?
    top = scopes.first
    owner = top.constant_path.slice
    rel = path.delete_prefix("app/models/").delete_suffix(".rb")+".rbs"
    sig = File.read(File.join(root,rel))
    raise unless sig.lines[1].split[1]=="::"+owner
    original = sig
    regexps = top.body.body.grep(Prism::ConstantWriteNode).select { Prism::RegularExpressionNode === _1.value }.map { _1.name.to_s }
    top.body.body.grep(Prism::DefNode).reject(&:receiver).each do |fn|
      proof = BooleanChain.infer(fn,regexps) or next
      key = [owner,"instance",fn.name.to_s]
      next if data["evidence"].any? { _1["key"]==key }
      before = sig.lines.map(&:chomp).grep(/^  def #{Regexp.escape(fn.name.to_s)}: .* -> untyped$/).first or next
      after = before.delete_suffix("untyped")+"bool"
      puts after
      sig = sig.sub(before) { after }
      data["evidence"] << {"key"=>key,"boot"=>data["boot"],"before"=>before,"after"=>after,
        "origin"=>{path:,sha:,proof:,regexps:,assumes:"ordinary Rails present? and SecurityUtils.secure_compare are boolean on normal exit; Ruby String match? with stable Regexp and standard is_a?. Revoke on source, constants, control flow, API or dispatch change."}}
    end
    next if sig==original
    RBS::Parser.parse_signature(sig)
    FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
    File.write(File.join(out,rel),sig)
  end
  File.write(out+".json",JSON.generate(data))
end
