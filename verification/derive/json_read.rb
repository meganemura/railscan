require "json"
require "rbs"
require "open3"
require "digest"
writes,rbs,out=ARGV
def atoms(t)
  RBS::Types::Union===t ? t.types.map(&:to_s) : [t.to_s]
end
def decode(text)
  members={}
  RBS::Parser.parse_signature(text).last.each do |d|
    d.members.select { _1.name==:as_json }.each do |m|
      owner=d.name.to_s
      raise if members.key?(owner) || m.kind!=:instance || !m.overloads.one?
      t=m.overloads.first.method_type.type.return_type
      members[owner]=if RBS::Types::Record===t
        {fields:t.all_fields.map { |k,(v,req)| raise unless Symbol===k; [k,{types:atoms(v),optional:!req}] },keys:[],values:[]}
      else
        raise unless t.name.to_s=="::Hash" && t.args.size==2
        {fields:[],keys:atoms(t.args.first),values:atoms(t.args.last)}
      end
    end
  end
  raise unless members.size==6
  members.values_at(*%w[::Comment ::Message ::Story ::Tag ::Topic ::User])
end
original=File.read(rbs)
lines=original.lines.grep(/def as_json:/)
raise unless lines.size==6
tests=[decode(original)]
[[2,"?comments:","comments:"],[2,"?comments_url:","?other:"],
 [0,"::Time | ",""],[1,"::String | ::Symbol","::Symbol"],
 [4,"comment_count: ::Integer | nil","comment_count: ::Integer"],
 [5,"bool | ::Integer","bool"]].each do |index,old,replacement|
  line=lines.fetch(index)
  raise unless line.include?(old)
  tests << decode(original.sub(line){line.sub(old,replacement)})
end
File.write(out,JSON.generate(tests))
rule="#{__dir__}/JsonFields.lean"
log,status=Open3.capture2e("lean","--run",rule,writes,out)
raise log unless status.success? && log.lines.map(&:strip).grep(/\A(true|false)\z/)==["true"]+["false"]*6
puts "six signatures accepted, six mutations rejected"
