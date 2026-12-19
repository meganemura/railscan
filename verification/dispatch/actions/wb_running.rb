require_relative "wb_union"
require "digest"
require "json"
peer_path,out,*stages=ARGV
boot="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
def read_rows(path)
  rows=File.readlines(path,chomp:true).map do |s|
    o,k,m,p,t=s.split("\t",5)
    [[o,k,m,p=="result" ? "return" : p.delete_prefix("param:")],t]
  end
  raise unless rows.size==943 && rows.to_h.size==943
  rows.to_h
end
first,header,*peers=File.readlines(peer_path,chomp:true)
raise unless first=="boot\t"+boot && header.start_with?("owner\tsingleton\tmethod\tslot\tid\tpremise\ttype")
links=peers.to_h{|s|r=s.split("\t",-1);[r.take(4),r]}
raise unless links.size==peers.size
base=read_rows("tmp/proj1598/base.tsv")
previous=base
deps={}
stages.each do |stage|
  path=Dir["tmp/proj*/wb#{stage}.tsv"].fetch(0)
  current=read_rows(path)
  raise unless current.keys.sort==base.keys.sort
  lost=current.keys.select { |k| current[k]=="untyped" && previous[k]!="untyped" }
  warn "withdrawals at #{stage}: #{lost.inspect}" unless lost.empty?
  unless lost.empty?
    expected = case stage
    when "826"
      %w[update_and_record_edit update_without_recording_edit].map { |m| ["::Leaf::Editable","false",m,"leaf_params"] } +
        [%w[::LeafablesController false default_leaf_params return]]
    when "1239"
      [%w[::Authentication::TokenLookup false find_access_token_by_header return]]
    end
    raise "unexpected withdrawal at #{stage}" unless lost.sort == expected
  end
  ledger="tmp/wb#{stage}.json"
  record=JSON.parse(File.read(ledger))
  records=record.key?("boot") ? [record] : record.values
  raise stage unless records.any? && records.all? { |r| Hash === r && r["boot"]==boot }
  pin="W#{stage}-"+Digest::SHA256.file(stage==stages.first ? path : ledger).hexdigest[0,16]
  current.each{|k,t|deps[k]=pin if previous[k]!=t}
  previous=current
end
counts=Hash.new(0)
File.open(out,"w") do |io|
  io.puts first,header
  previous.each do |key,t|
    next if t==base[key] || t=="untyped"
    kind=base[key]=="untyped" ? "gain" : "changed"
    match=links[key]
    comp=match ? WBUnion.compare(t,match.fetch(6)) : "not_in_peer_delta"
    counts[[kind,comp]]+=1
    id="D"+Digest::SHA256.hexdigest(([boot]+key).join("\t"))[0,12]
    io.puts [*key,id,deps.fetch(key),t,kind,match&.fetch(4),comp].join("\t")
  end
end
p counts
p links.keys.group_by{|k| !previous.key?(k) ? :absent : previous[k]=="untyped" ? :open : previous[k]==base[k] ? :baseline : :overlap}.transform_values(&:size)
