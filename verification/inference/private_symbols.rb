# frozen_string_literal: true
require "prism"
require "json"
require "digest"
require "fileutils"

module PrivateSymbols
  module_function

  def evidence(name,owner,files,indexes)
    sites = {}
    definitions = []
    files.each do |path,source|
      next unless source.include?(name)
      return unless path.end_with?(".rb")
      tree = Prism.parse(source)
      return unless tree.success?
      queue = [tree.value]
      queue.each do |n|
        queue.concat(n.compact_child_nodes)
        case n
        when Prism::DefNode
          definitions << path if n.name.to_s == name
        when Prism::SymbolNode, Prism::StringNode
          return if n.unescaped == name
        when Prism::CallNode
          next unless n.name.to_s == name
          return if n.receiver || n.block || n.arguments&.arguments&.size != 1
          arg = n.arguments.arguments.first
          return unless Prism::SymbolNode === arg && /\A[a-z_]\w*\z/.match?(arg.unescaped)
          sites[[path,n.location.start_line,n.location.start_character_column]] = ":" + arg.unescaped
        end
      end
    end
    return unless definitions.one? && sites.any? && indexes.size == 2
    target = "::#{owner}##{name}"
    return unless indexes.all? do |idx|
      rows = idx.select { |_,c| c["method_name"] == name }
      rows.size == sites.size && rows.all? { |_,c| c["method_decls"] == [target] } &&
        rows.map { |p,c| [p,*c.fetch("start").values_at("line","column")] }.sort == sites.keys.sort
    end
    {target:,sites:sites.map { |k,v| [*k,v] },definition:definitions.first,
     type:"(#{sites.values.uniq.sort.join(' | ')})",
     assumptions:"closed private call set including callbacks, no reflection, aliases, external invocation or dispatch changes"}
  end
end

if $PROGRAM_NAME == __FILE__
  app,root,ledger,out,*paths = ARGV
  indexes = paths.map do |p|
    JSON.parse(File.read(p)).fetch("files").flat_map { |f| Array(f["calls"]).map { [f["path"],_1] } }
  end
  files = Dir.glob("{app,config,db,lib,test}/**/*.{rb,erb}",base:app).sort.to_h { [_1,File.read(File.join(app,_1))] }
  manifest = files.transform_values { Digest::SHA256.hexdigest(_1) }
  data = JSON.parse(File.read(ledger))
  data.fetch("sources").each { |path,d| raise path unless manifest[path] == d }
  data["sources"] = manifest
  raise if File.exist?(out)
  FileUtils.mkdir_p(out)
  files.each_key do |path|
    next unless path.start_with?("app/controllers/") && path.end_with?(".rb")
    rel = path.delete_prefix("app/controllers/").sub(/\.rb$/, ".rbs")
    src = File.join(root,"sig/sigfactory",rel)
    next unless File.file?(src)
    text = File.read(src)
    owner = text[/^class ::([\w:]+)/,1] or next
    text.lines.each do |line|
      m = /^  private def (\w+[!?]?): \(untyped (\w+)\)/.match(line) or next
      proof = PrivateSymbols.evidence(m[1],owner,files,indexes)
      next unless proof && proof[:definition] == path
      fresh = line.sub("(untyped ","("+proof[:type]+" ")
      text = text.sub(line,fresh)
      dst = File.join(out,rel)
      FileUtils.mkdir_p(File.dirname(dst))
      File.write(dst,text)
      p [owner,fresh]
      data["evidence"] << {key:[owner,"instance",m[1]],boot:data["boot"],before:line,after:fresh,origin:proof}
    end
  end
  File.write(out+".json",JSON.generate(data))
end
