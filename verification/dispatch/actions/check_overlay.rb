require "json"
require "digest"
require "rbs"
require "prism"
root,out,saved,boot = ARGV
boot ||= saved
facts = JSON.parse(File.read("#{boot}/full/facts.json"))
controllers = facts["controllers"].to_h { [_1["name"],_1] }
%w[default full].each do |mode|
  prefix = "#{out}/#{File.basename(saved)}-#{mode}"
  rows = JSON.parse(File.read(prefix+".json"))
  targets = rows.select { _1["status"] == "add" }
  raise unless targets.map { _1.values_at("path","sha","byte") }.uniq.size == targets.size
  files = targets.group_by { _1.fetch("file") }
  raise unless Dir.glob("**/*.rbs",base:prefix).sort == files.keys.sort
  ledger = files.map do |f,group|
    base = File.read("#{saved}/#{mode}/sig/sigfactory/#{f}")
    modified = File.read("#{prefix}/#{f}")
    RBS::Parser.parse_signature(modified)
    changed = base.lines.zip(modified.lines).reject { |a,b| a == b }
    raise unless base.lines.size == modified.lines.size && changed.size == group.size
    group.each do |r|
      raise unless changed.one? { |a,b| a.include?("def #{r['name']}:") && a.end_with?(" -> untyped\n") && a.delete_suffix("untyped\n")+"(#{r['proposed']})\n" == b }
    end
    [f,Digest::SHA256.hexdigest(base),Digest::SHA256.hexdigest(modified)]
  end
  inherited = JSON.parse(File.read("#{out}/routes.json"))["added"].filter_map do |key,plan|
    deps = plan["exits"].flat_map { _1["needs"] }
    token = deps.find { _1.start_with?("argument identity/") }
    next unless token
    path,sha = deps.grep(/@/).last.split("@")
    src = File.binread("#{root}/#{path}")
    raise unless facts["inputs"]["files"][path] == sha && Digest::SHA256.hexdigest(src) == sha
    node = Prism.parse(src).value.breadth_first_search { Prism::DefNode === _1 && _1.name_loc.start_offset == token.split("/").last.to_i }
    loc = controllers.dig(key.first,"defined",node.name.to_s)
    raise unless loc == {"path"=>path,"line"=>node.location.start_line}
    [key,node.name,loc,sha]
  end
  p [mode,targets.size,files.size,inherited]
  File.write(prefix+"-checks.json",JSON.pretty_generate({ledger:,inherited:,accepted:false}))
end
