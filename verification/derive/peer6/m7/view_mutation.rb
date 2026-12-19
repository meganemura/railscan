require_relative "forward_catalog"
base,rails,out=ARGV
rows=JSON.parse(pin("#{base}/view.json","fd2f2c18ee6383037befe8cbf0d7b834af1d9b32b1b6e64d2bfad011878a0571"))
sha="13a17a538f63cfcdad70377fa448a7a86ef5e97b81e325ca1644c6be69710894"
raise unless pin("#{rails}/accessors.rb",sha).include?('def #{sym}=(val); @@#{sym} = val; end')
fields=%w[sanitizer allowed_tags allowed_attributes scrubber]
deps=fields.each_with_index.to_h{|field,i|[field,[i]]}
deps["sanitizer_allowed_tags"]=[0,1]
deps["sanitizer_allowed_attributes"]=[0,2]
# Rendering and sanitization contracts depend on all four settings.
relevant=rows.select{|r|r["key"].start_with?("::ActionText::ContentHelper#")}
raise unless relevant.size==176
Dir.mkdir(out)
file="#{out}/deps.json"
File.write(file,JSON.generate(relevant.map{|r|deps.fetch(r["method"],[0,1,2,3])}))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/ViewMutation.lean",file)
raise log unless ok.success? && !log.include?("sorryAx")
masks=JSON.parse(log.lines.last)
raise unless masks.size==16 && masks.first.all? && masks.last.none?
File.write("#{out}/masks.json",JSON.generate(masks))
FileUtils.cp_r("#{base}/sig",out)
by=relevant.to_h{|r|[r.values_at("iface","method"),r]}
Dir.glob("#{out}/sig/**/*.rbs").sort.each do |path|
  s=File.read(path)
  edits=[]
  RBS::Parser.parse_signature(s).last.grep(RBS::AST::Declarations::Interface).each do |d|
    iface=d.name.to_s
    next unless iface.end_with?("::_View")
    d.members.each do |m|
      name=m.name.to_s
      loc=m.overloads.first.method_type.location
      r=by.delete([iface,name])
      if r
        raise name unless branches(m)==[r["provider"]]
        r["changed"]=false
        edits<<[loc.start_pos,loc.end_pos,r["original"]]
      elsif name.end_with?("=") && fields.include?(name.delete_suffix("="))
        source=relevant.fetch(relevant.index{|e|e["iface"]==iface && e["method"]==name.delete_suffix("=")})
        raise unless source["active"].any? && source["active"].all?
        orig=branches(m).first
        raise orig unless orig=="(untyped val) ?{ (?) -> untyped } -> untyped"
        target="[T] (T val) ?{ (?) -> untyped } -> T"
        edits<<[loc.start_pos,loc.end_pos,target]
        rows<<source.merge("method"=>name,"key"=>source["key"]+"=","provider"=>target,
          "original"=>orig,"changed"=>true,"sha"=>sha,"requires"=>"unmodified generated writer, shared cell")
      end
    end
  end
  edits.sort.reverse_each{|a,z,t|s[a...z]=t}
  File.write(path,s) unless edits.empty?
end
raise unless by.empty? && rows.count{|r|r["sha"]==sha}==64
File.write("#{out}/view.json",JSON.generate(rows))
p masks.map{|m|m.count(true)}
