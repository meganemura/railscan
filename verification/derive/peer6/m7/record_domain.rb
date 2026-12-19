require "json"
require "digest"
base,root=ARGV
def scan(root)
  rows=[]
  files=Dir.glob("sig/**/*.rbs",base:root).sort.to_h do |file|
    lines=File.readlines("#{root}/#{file}")
    k=nil
    hosts=nil
    lines.each_with_index do |line,i|
      if (m=line.match(/^interface (::[\w:]+::_(Record|Shared))$/))
        k=m[1]
        hosts=if m[2]=="Shared"
          lines.fetch(i-1).match(/^%a\{implemented_by: (.+)\}$/)[1].split(", ")
        else
          [k.delete_suffix("::_Record")]
        end
      elsif line=="end\n"
        k=nil
      elsif k && (m=line.match(/^  (?:%a\{[^}]+\} )?def (\S+): (.+)$/))
        rows<<{iface:k,name:m[1],hosts:,file:file.delete_prefix("sig/"),line:i,raw:m[2]}
      end
    end
    [file,lines]
  end
  [rows,files]
end
rows,files=scan(base)
after,changed=scan(root)
raise unless rows.size==552 && rows.size==after.size
raise unless files.keys==changed.keys && files.size==849 && files.key?("sig/_external_names.rbs")
keys=[]
rows.zip(after).each do |r,x|
  raise unless r.except(:raw)==x.except(:raw)
  next if r==x
  raise unless r[:raw].end_with?(" -> untyped") && !x[:raw].end_with?(" -> untyped")
  keys<<r.values_at(:iface,:name)
  orig=files.fetch("sig/"+r[:file])
  orig[r[:line]]=orig.fetch(r[:line]).sub(r[:raw]){x[:raw]}
end
raise unless keys.size==2 && files==changed
File.write("#{root}/domain.json",JSON.generate(rows))
p keys
