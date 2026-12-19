require_relative "forward_catalog"
base,graph,log,out=ARGV
g=JSON.parse(pin(graph,"78533e3d94e33bb2555611f556c04a2c37d09ae85d38b689a06960fcd816872a"))
kept=JSON.parse(File.readlines(log).last)
raise unless kept.size==21 && kept.first.size==10
typed=kept.first
raise unless typed.sort==g.select{|n|n["result"]=="true?"}.map{|n|n["key"]}.sort
original=catalog(base)
plan=typed.map do |k|
  owner,single,name=k.split("#")
  file,m=original.fetch(owner+(single=="true" ? "." : "#")+name)
  raise unless m.overloads.one?
  loc=m.overloads.first.method_type.type.return_type.location
  [file,k,loc.start_pos,loc.end_pos,loc.source]
end.group_by(&:first)
Dir.mkdir(out)
masks=[]
kept.uniq.each_with_index do |live,i|
  raise unless (live-typed).empty?
  dir="#{out}/#{i}"
  Dir.mkdir(dir)
  names=[]
  plan.each do |file,edits|
    path=file.delete_prefix("#{base}/")
    dest="#{dir}/#{path}"
    FileUtils.mkdir_p(File.dirname(dest))
    text=File.read(file)
    edits.sort_by{|r|-r[2]}.each do |_,key,a,z,ty|
      raise unless text[a...z]==ty
      text[a...z]="untyped" unless live.include?(key)
    end
    File.write(dest,text)
  end
  decoded=catalog(dir)
  plan.keys.each do |file|
    original.each do |key,(path,m,_)|
      next unless path==file
      _,read=decoded.fetch(key)
      node=key.include?("#") ? key.sub("#","#false#") : key.sub(".","#true#")
      expect=branches(m)
      if typed.include?(node)
        names << node
        expect=expect.map{|s|s.sub(/ -> (?:true\?|\(true \| nil\))$/," -> untyped")} unless live.include?(node)
        result=read.overloads.first.method_type.type.return_type.to_s
        raise node unless (result!="untyped")==live.include?(node)
      end
      raise key unless m.visibility==read.visibility && expect==branches(read)
    end
  end
  raise unless names.sort==typed.sort
  masks<<{live:,trials:kept.each_index.select{|j|kept[j]==live}}
end
File.write("#{out}/masks.json",JSON.generate(masks))
p [plan.size,masks.size,kept.map(&:size)]
