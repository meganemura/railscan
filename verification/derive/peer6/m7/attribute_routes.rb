# Research variant only. Named keys do not close the string-hash overload.
require_relative "mint_replay"
require "fileutils"
require "open3"
prior,out=ARGV
a=JSON.parse(pin("#{prior}/decoded.json","ccc385f208e09d5c898b853a2619a850e7a0a70c0715d7c7a0910d1b7520374e"))
pin("#{prior}/certificate.json","f12c0dd05f9a9d97f2d7f58a38c822f076e5d0843d6e7fbd27219d74545bf058")
def routes(src,key)
  targets={}
  loose=[]
  RBS::Parser.parse_signature(src).last.each do |decl|
    decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      m.overloads.each_with_index do |o,i|
        f=o.method_type.type
        slot=[decl.name.to_s,m.kind,m.name,i]
        field=f.optional_keywords[key]&.type
        arg=f.required_positionals.first&.type
        if arg.is_a?(RBS::Types::Record)
          field=arg.optional_fields[key]
        elsif arg.to_s=="::Hash[::String, untyped]"
          loose<<slot
        end
        next unless field
        raise if targets.key?(slot)
        targets[slot]=field
      end
    end
  end
  [targets,loose.select{|s|targets.keys.any?{|t|t.take(3)==s.take(3)}}]
end
raise if File.exist?(out)
Dir.mkdir(out)
%w[sig decoded.json certificate.json].each{|name|FileUtils.cp_r("#{prior}/#{name}",out)}
File.write("#{out}/ledger.json",JSON.generate({rules:{},depends:[779,38,777,788,36,40],withdrawal:"invalidate on dispatch, schema, alias or reader change. String hashes and proxy setters unresolved."}))
ledger=[]
cells=[]
[[779,777,788],[38,36,40]].each do |input,l,r|
  row=a.fetch(input-2)
  path="#{out}/sig/#{row.fetch("path")}"
  key=row["key"][2].delete_suffix("=").to_sym
  text=File.read(path)
  before,loose=routes(text,key)
  raise unless before.size==28 && before.values.all?{|t|t.to_s=="untyped"}
  before.values.sort_by{|t|-t.location.start_pos}.each do |t|
    loc=t.location
    raise unless text[loc.start_pos...loc.end_pos]=="untyped"
    text[loc.start_pos...loc.end_pos]=row.fetch("type")
  end
  File.write(path,text)
  after,again=routes(File.read(path),key)
  raise unless after.keys==before.keys && loose==again
  reads=[l,r].map do |n|
    t=RBS::Parser.parse_type(a.fetch(n-2)["type"])
    (t.is_a?(RBS::Types::Union) ? t.types : [t]).map(&:to_s)
  end
  after.each do |slot,t|
    raise unless t.to_s==row["type"]
    cells<<{instanceRead:reads[0],classRead:reads[1],instanceWrite:[t.to_s],classWrite:[]}
  end
  ledger<<{source:input,readers:[l,r],named:after.keys,unresolvedStringHashes:loose}
  p [key,after.size,loose.size]
end
File.write("#{out}/routes.json",JSON.pretty_generate(ledger))
file="#{out}/route_cells.json"
File.write(file,JSON.generate(cells))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"SharedWriter.lean"),file)
raise log unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true]*56
