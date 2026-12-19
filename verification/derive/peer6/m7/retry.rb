require "prism"
require "json"
require "digest"
require "rbs"
require "open3"

root,dir,out=ARGV
def pin(path,sha)
  text=File.binread(path)
  raise path unless Digest::SHA256.hexdigest(text)==sha
  text
end
base=pin("#{dir}/combined.tsv","27b2228de94a06554cdcc055a9e1f59efd4b0d6d8c7eac49b3b3c278d209440f").lines
file=pin("#{dir}/combined.rbs","f0f7947c9fb13f3fee5727047ca0f86d9eb027692ab2da525bde0d0310f5f778")
rotation="app/models/oauth/refresh_token/rotation.rb"
model="app/models/oauth/refresh_token.rb"
src=pin("#{root}/#{rotation}","d8ed546800a5baf5c32cbaca3cb38c2d71d819384476336affe0bba148a84f70")
pin("#{root}/#{model}","57bde4111a429e25cf5c6ad3ea92c925f33b59ef5b78bc1c74ce6521aaa53f88")
calls=[]
writes=[]
Dir.glob("#{root}/app/**/*.rb").sort.each do |path|
  tree=Prism.parse(File.binread(path))
  raise path unless tree.success?
  nodes=[tree.value]
  until nodes.empty?
    n=nodes.pop
    rel=path.delete_prefix("#{root}/")
    if Prism::CallNode===n && n.name==:rotate_to?
      calls<<[rel,n.location.start_offset,n.slice]
    elsif Prism::AssocNode===n && n.key.slice=="successor_raw_token:"
      writes<<[rel,n.location.start_offset,n.value.slice]
    end
    nodes.concat(n.compact_child_nodes)
  end
end
raise unless calls.one? && calls[0].first==rotation && calls[0].last=="rotate_to?(successor)"
raise unless writes.map{|w|[w.first,w.last]}.sort==[[rotation,"encryptor.encrypt_and_sign(successor.raw_token)"],[model,"nil"],[rotation,"nil"]].sort
mod=Prism.parse(src).value.statements.body.first
raise unless mod.constant_path.slice=="Oauth::RefreshToken::Rotation"
defs=mod.body.body.grep(Prism::DefNode).to_h{|n|[n.name,n]}
assign,guard=defs.fetch(:rotate_freshly!).body.body
raise unless Prism::LocalVariableWriteNode===assign && assign.name==:successor &&
  assign.value.name==:generate! && assign.value.receiver.slice=="self.class" &&
  guard.predicate.location.start_offset==calls.first[1]
raise unless defs.fetch(:rotate_to?).parameters.slice=="successor" &&
  defs.fetch(:decrypted_successor_raw_token).slice.include?("rescue ActiveSupport::MessageEncryptor::InvalidMessage")
raise unless base[713].chomp.split("\t")==%w[::Oauth::RefreshToken true generate! return ::Oauth::RefreshToken]
log,status=Open3.capture2e("lean",File.join(__dir__,"Retry.lean"))
raise log unless status.success?
puts log
Dir.mkdir(out)
[true,false].product([true,false]).each do |storage,closed|
  rows=base.dup
  rbs=file.dup
  # Revoke the entire accessor pair, not just the retry edge.
  unless storage
    [700,701].each{|i|rows[i-1]=rows[i-1].sub(/[^\t]+\n\z/,"untyped\n")}
    rbs=RBS::Parser.parse_signature(rbs).last.reject{|d|d.name.to_s=="::Oauth::RefreshToken"}.map{|d|d.location.source+"\n"}.join
  end
  if storage || closed
    rbs<<"module ::Oauth::RefreshToken::Rotation\n"
    if storage
      rows[718]=rows[718].sub(/untyped$/,"::String?")
      rbs<<"  private def decrypted_successor_raw_token: () -> ::String?\n"
    end
    if closed
      rows[723]=rows[723].sub(/untyped$/,"::Oauth::RefreshToken")
      rbs<<"  private def rotate_to?: (::Oauth::RefreshToken) -> bool\n"
    end
    rbs<<"end\n"
  end
  name="#{out}/storage-#{storage}-direct-#{closed}"
  File.write("#{name}.rbs",rbs)
  File.write("#{name}.tsv",rows.join)
  parsed=RBS::Parser.parse_signature(File.read("#{name}.rbs")).last
  ms=parsed.flat_map(&:members)
  raise unless ms.count{|m|m.name==:decrypted_successor_raw_token}==(storage ? 1 : 0)
  raise unless ms.count{|m|m.name==:rotate_to?}==(closed ? 1 : 0)
  raise unless parsed.any?{|d|d.name.to_s=="::Oauth::RefreshToken"}==storage
  data=rows.drop(1).map{|l|l.chomp.split("\t")}
  count=data.count{|r|r.last!="untyped"}
  raise unless count==384+(storage ? 3 : 0)+(closed ? 1 : 0)
  p [storage,closed,count,data.group_by{|r|r.take(3)}.values.map{|g|g.map{|x|x.last=="untyped"}.uniq.then{|u|u.size==2 ? :partial : u.first ? :missing : :full}}.tally]
end
File.write("#{out}/retry.json",JSON.pretty_generate({calls:calls,writes:writes,
  direct:["private direct callers complete",714,"factory and receiver binding", "no local rebinding"],
  storage:["newly created successor retains generated string","no other stored payload origins, including historical data",
    "successful decoding restores stored value or nil","stable getter and no later alias overwrite for local refinement"],
  dependent:[700,701,719],direct_slot:724}))
