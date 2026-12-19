require "json"
# No positional pairing inside a collision group, even when order happens to agree.
def groups(path)
  files=JSON.parse(File.read(path)).fetch("files")
  errors=files.flat_map { |f| f.fetch("diagnostics").map { |d| [f["path"],d] } }.tally
  calls=Hash.new { |h,k| h[k]=[] }
  files.select { _1["kind"]=="ruby" }.each do |f|
    raise unless f.fetch("status")=="typed"
    f.fetch("calls").each do |c|
      key=[f.fetch("path"),*c.values_at("start","end","method_name")]
      calls[key] << c.slice("kind","method_decls","return_type")
    end
  end
  [errors,calls]
end
base,after,out=ARGV
diag,old=groups(base)
now,cur=groups(after)
delta={missing:old.keys-cur.keys,added:cur.keys-old.keys,held:[],drift:[],gains:[],errors_added:[],errors_removed:[]}
(now.keys|diag.keys).each do |k|
  diff=now.fetch(k,0)-diag.fetch(k,0)
  delta[diff>0 ? :errors_added : :errors_removed] << [k,diff.abs] unless diff.zero?
end
(old.keys & cur.keys).each do |key|
  a,b=old[key],cur[key]
  unless a.one? && b.one?
    delta[:held] << key
    delta[:drift] << [key,a,b] unless a.tally==b.tally
    next
  end
  x,y=a.first,b.first
  if (x["kind"]=="typed" && x.values_at("kind","method_decls")!=y.values_at("kind","method_decls")) ||
      (x["return_type"]!="untyped" && x["return_type"]!=y["return_type"])
    delta[:drift] << [key,x,y]
  elsif x["return_type"]=="untyped" && y["return_type"] && !y["return_type"].include?("untyped")
    delta[:gains] << key
  end
end
p delta.transform_values(&:size)
File.write(out,JSON.pretty_generate(delta))
