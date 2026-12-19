# frozen_string_literal: true
require "json"
require "digest"
require "fileutils"
require "prism"

# Conditional transfer only for an immediate alias in a reviewed dependency.
module AliasExit
  module_function
  def pair(src, owner, name)
    tree = Prism.parse(src)
    return unless tree.success?
    body = tree.value.statements
    owner.split("::").each do |part|
      mods = body.body.grep(Prism::ModuleNode).select { _1.constant_path.slice == part }
      return unless mods.one?
      body = mods.first.body
      return unless Prism::StatementsNode === body
    end
    fn, copy = body.body
    return unless body.body.size == 2 && Prism::DefNode === fn && !fn.receiver && fn.name.to_s == name
    return unless Prism::CallNode === copy && !copy.receiver && copy.name == :alias_method && !copy.block
    args = copy.arguments&.arguments.to_a
    return unless args.size == 2 && args.all? { Prism::SymbolNode === _1 } && args.last.unescaped == name
    return if args.first.unescaped == name
    [name,args.first.unescaped,fn.location.start_line,copy.location.start_line]
  end
end

if $PROGRAM_NAME == __FILE__
  facts,lock,src,root,ledger,out = ARGV
  data = JSON.parse(File.read(ledger))
  raise unless Digest::SHA256.file(facts).hexdigest == data.fetch("boot")
  revision = "439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7"
  raise unless File.read(lock).include?("  remote: https://github.com/rails/rails.git\n  revision: #{revision}\n")
  digest = Digest::SHA256.file(src).hexdigest
  raise unless digest == "e6715b1f0d75c6cedbacc9fbe58136f668763905013e7aae8998d41def375aa1"
  owner = "ActionText::TagHelper"
  target,other,line,site = AliasExit.pair(File.read(src),owner,"rich_textarea_tag")
  raise unless other
  ns = JSON.parse(File.read(facts)).fetch("namespaces").select { _1["name"].delete_prefix("::") == owner }
  raise unless ns.one? && ns.first.fetch("prepends").empty?
  rel = "action_text/tag_helper.rbs"
  sig = File.read(File.join(root,rel))
  raise unless sig.lines.grep(/^module /).one? && sig.include?("module ::#{owner} ")
  methods = ns.first.fetch("defined_methods")
  shape = [%w[req name],%w[opt value],%w[opt options],%w[block block]]
  [target,other].each do |name|
    rows = methods.select { _1["name"] == name && !_1["singleton"] }
    raise unless rows.one? && rows.first["parameters"] == shape && rows.first["visibility"] == "public"
    key = [owner,"instance",name]
    raise if data["evidence"].any? { _1["key"] == key }
    old = "  def #{name}: (untyped name, ?untyped value, ?untyped options) ?{ (?) -> untyped } -> untyped"
    raise unless sig.lines.map(&:chomp).count(old) == 1
    fresh = old.delete_suffix("untyped")+"::String"
    sig = sig.sub(old,fresh)
    dep = name == target ? ["ActionView::Helpers::RenderingHelper","instance","render"] : [owner,"instance",target]
    data["evidence"] << {key:,boot:data["boot"],before:old,after:fresh,origin:{
      revision:,digest:,line:,site:,shape:,edges:[{dispatch:dep}],
      axiom:"ordinary editor tag component renders HTML String on normal exit; immediate alias copies definition",
      assumes:"standard Action Text editor, no custom renderer, nonlocal exit, replacement, or additional dispatch. Withdraw both on source, boot, editor config or lookup change."}}
    puts fresh
  end
  raise if File.exist?(out)
  FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
  File.write(File.join(out,rel),sig)
  File.write(out+".json",JSON.generate(data))
end
