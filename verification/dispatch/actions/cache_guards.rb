require_relative "forward_exit"

def guards(tree,c,wrapper,field,loader)
  fn=all(tree,Prism::DefNode).find { _1.name==field["entry"].to_sym }
  return unless c["actions"].include?(field["entry"]) && c.dig("defined",field["entry"],"line")==fn.location.start_line
  body=wrapper.body.body.first
  return unless Prism::IfNode===body && body.statements.slice=="yield" &&
    body.predicate.slice=="Rails.env.development? || @user || filtered_tags.any?"
  return if all(fn,Prism::InstanceVariableWriteNode).any? { _1.name==:@user }
  c["callbacks"].each_with_index do |cb,i|
    next if cb["conditional"] || !cb["method"] || cb["except"].include?(field["entry"])
    next if cb["only"] && !cb["only"].include?(field["entry"])
    site=c.dig("defined",cb["method"]) or next
    matches=all(loader.call(site["path"]),Prism::DefNode).select { _1.name.to_s==cb["method"] && _1.location.start_line==site["line"] }
    next unless matches.one? && Prism::StatementsNode===matches.first.body && matches.first.body.body.one?
    branch=matches.first.body.body.first
    next unless Prism::IfNode===branch && branch.predicate.slice=="@user" && Prism::ElseNode===branch.subsequent
    halt=branch.subsequent.statements.body.last
    next unless Prism::CallNode===halt && !halt.receiver && halt.name==:redirect_to
    return {callback:cb["method"],index:i,site:,negative:halt.slice,positive:body.predicate.slice}
  end
  nil
end

root,saved,cache,out=ARGV
raise if File.exist?(out)
facts=JSON.parse(File.read("#{saved}/full/facts.json"))
data=JSON.parse(File.read(cache))
raise unless data["boot"]==Digest::SHA256.file("#{saved}/full/facts.json").hexdigest
trees={}
loader=lambda do |path|
  trees[path] ||= begin
    s=File.binread("#{root}/#{path}")
    raise unless Digest::SHA256.hexdigest(s)==facts.dig("inputs","files",path)
    Prism.parse(s).value
  end
end
rows=data["rows"].flat_map do |row|
  c=facts["controllers"].find { _1["name"]==row["owner"] }
  tree=loader.call(c["defined"].fetch("get_from_cache")["path"])
  wrapper=all(tree,Prism::DefNode).find { _1.name==:get_from_cache }
  row["fields"].map do |field|
    proof=guards(tree,c,wrapper,field,loader) unless ENV["REVOKE"]=="login"
    field.merge(owner:row["owner"],proof:,channels:proof ? ["yield"] : %w[yield hit miss retry])
  end
end
pairs=rows.group_by { |r| [r[:owner],r["values"].map { _1.values_at("key","expr") }] }.values.select { _1.size>1 }
p [rows.size,rows.select { _1[:proof] }.map { _1["entry"] },pairs.map { |group| group.map { _1["entry"] } }]
File.write(out,JSON.pretty_generate({rows:,verified:false,boot:data["boot"],sources:facts["inputs"]["files"].slice(*trees.keys),
  assumptions:["recorded action entry through login callback; successful redirect halts process_action",
    "no @user change after the guard, including nested calls; normal Rails truthiness",
    "same option expression does not imply a shared cache hit; no claim of key uniqueness"]}))
