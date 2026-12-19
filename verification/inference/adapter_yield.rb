# frozen_string_literal: true
require_relative "class_cell"

module AdapterYield
  module_function
  def normal(fn,cls,owner)
    return unless Prism::StatementsNode === fn.body
    last = fn.body.body.last
    return unless Prism::YieldNode === last && last.arguments&.arguments&.one?
    return if fn.body.breadth_first_search { |n| %i[return_node rescue_node rescue_modifier_node break_node ensure_node].include?(n.type) ||
      (Prism::YieldNode === n && n!=last) }
    value = last.arguments.arguments.first
    case value
    when Prism::SelfNode then owner
    when Prism::CallNode
      return unless value.name==:new && !value.block && Prism::ConstantReadNode === value.receiver && !value.safe_navigation?
      defs = cls.body.body.grep(Prism::ConstantWriteNode).select { _1.name==value.receiver.name }
      return unless defs.one?
      rhs = defs.first.value
      return unless Prism::CallNode === rhs && rhs.receiver&.slice=="Struct" && rhs.name==:new
      "#{owner}::#{value.receiver.name}"
    end
  end
  def rel(owner)
    owner.delete_prefix("::").gsub("::","/").gsub(/([a-z\d])([A-Z])/,'\1_\2').downcase+".rbs"
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,input,out = ARGV
  raise if File.exist?(out)
  d = JSON.parse(File.read(input))
  rows = d["evidence"]
  rows.dup.each do |cell|
    next unless cell["origin"].is_a?(Hash) && cell["key"][1]=="instance" && cell.dig("origin","writes") && cell.dig("origin","types")&.any?
    cell["origin"]["writes"].each do |p,site,write,type|
      next unless write && type.start_with?("::")
      src = File.read(File.join(app,p))
      raise unless Digest::SHA256.hexdigest(src)==d["factory_scan"][p]
      mod = Prism.parse(src).value.statements.body.first
      cls = mod.body.body.grep(Prism::ClassNode).find { "::#{mod.constant_path.slice}::#{_1.constant_path.slice}"==type } or raise
      file = AdapterYield.rel(type)
      sig = File.read(File.join(root,file))
      cls.body.body.grep(Prism::DefNode).each do |fn|
        next if fn.receiver
        arg = AdapterYield.normal(fn,cls,type) or next
        key = [type.delete_prefix("::"),"instance",fn.name.to_s]
        next if rows.any? { _1["key"]==key }
        before = sig.lines.map(&:chomp).grep(/^  def #{fn.name}: \(.*\) \?\{ \(\?\) -> untyped \} -> untyped$/).first or next
        after = before.sub(": (",": [Result] (").sub("?{ (?) -> untyped } -> untyped","?{ (#{arg}) -> Result } -> Result")
        sig = sig.sub(before){ after }
        rows << {"key"=>key,"boot"=>d["boot"],"before"=>before,"after"=>after,"verified"=>false,
          "origin"=>{path:p,site:,write:,dependency:cell["key"],offset:fn.body.body.last.location.start_offset,arg:,
            assumes:"Ordinary method return after single tail yield, self or standard nested Struct constructor. No block raises. Nonlocal exits not summarized. Revoke on constructor, class binding, adapter or exit change."}}
        puts after
      end
      RBS::Parser.parse_signature(sig)
      FileUtils.mkdir_p(File.dirname(File.join(out,file)))
      File.write(File.join(out,file),sig)
    end
  end
  File.write(out+".json",JSON.generate(d))
end
