require "json"
require "digest"
require "prism"
require "rbs"
require "tmpdir"
root,proof,out=ARGV
rows=JSON.parse(File.read(proof)).fetch("results")
hold=ENV.fetch("HOLD","").split(",")
raise unless rows.size==18
index={}
rows.each do |r|
  src=File.read(File.join(root,r["file"]))
  raise unless Digest::SHA256.hexdigest(src)==r["sha"]
  klass=Prism.parse(src).value.statements.body.first
  klass.body.body.grep(Prism::DefNode).each do |m|
    next unless Prism::StatementsNode===m.body && m.body.body.one?
    t=m.body.body.first
    next unless Prism::CallNode===t && t.name==:respond_to && t.location.start_line==r["start"]["line"]
    key="::#{klass.constant_path.slice}##{m.name}"
    raise if index.key?(key)
    index[key]=r
  end
end
def atoms(type)
  return [] unless type
  type.delete("()").split(" | ").uniq.sort
end
proofs=rows.flat_map do |r|
  r["branches"].flat_map do |fmt,exits|
    exits.filter_map do |line,decl,type|
      target=index[decl]
      next unless target && !target.equal?(r)
      arms=target["branches"]
      raise unless arms.map(&:first)==r["branches"].map(&:first)
      raise unless atoms(type)==atoms(target["normal"]) && r["normal"]
      precise=arms.to_h.fetch(fmt).map(&:last).uniq
      deps=["matched_mime","ordinary_negotiation","stable_nested_lookup"]
      routes={"request"=>["same_ordered_request","same_registered_formats"],
              "response"=>["outer_media_set","media_preserved","mismatch_raises"]}
      live=routes.select{|_,req|!hold.intersect?(req+deps)}.keys
      other=r["branches"].flat_map{|_,entries|entries.reject{|entry|entry==[line,decl,type]}.map(&:last)}
      result=atoms((other+(live.empty? ? [type] : precise)).join(" | ")).join(" | ")
      RBS::Parser.parse_type(result,require_eof:true)
      {file:r["file"],source:r["start"],line:,decl:,fmt:,deps:,routes:,live:,general:r["normal"],result:}
    end
  end
end
raise unless proofs.one?
File.write(out,JSON.pretty_generate({proof:Digest::SHA256.file(proof).hexdigest,proofs:,hold:,
 verified:false,rename:false}))
p proofs.first.values_at(:live,:result)
