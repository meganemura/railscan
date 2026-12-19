require_relative "wb_history_paths"
require "json"
prior,dir=ARGV
def slots(path)
  pairs=File.readlines(path,chomp:true).map{|line|*key,type=line.split("\t");[key,type]}
  raise unless pairs.size==943 && pairs.to_h.size==943
  pairs.to_h
end
base=slots(prior+"/count/sigfactory.tsv")
modes=JSON.parse(File.read(dir+"/scenario.json")).fetch("modes")
raise unless modes.size==4
modes.each_with_index do |m,i|
  now=slots("#{dir}/count#{i}/sigfactory.tsv")
  changes=now.select{|key,t|base.fetch(key)!=t}
  expected={}
  if (i & 1)>0
    expected[["::QrCodeLink","false","initialize","param:url"]]="::String"
    expected[["::QrCodeLink","false","url","result"]]="::String"
  end
  expected[["::Oauth::RefreshToken::Rotation","false","decrypted_successor_raw_token","result"]]="::String?" if i>=2
  raise changes.inspect unless changes==expected
  raise unless m["state"]["fresh"]==["String"]
  raise unless m["state"]["init"].include?("unknown")==i.even?
  raise unless m["state"]["retry"].include?("unknown")== (i<2)
end
all=%w[qr rotation]
%w[template test qr_history initialize sign roundtrip factory].each do |dep|
  p=HistoryPaths.solve(empty:all,lost:[dep])
  raise if p[:reader] || p[:init] || !p[:retry]
end
%w[tap rotate rotation_history deserialize missing].each do |dep|
  p=HistoryPaths.solve(empty:all,lost:[dep])
  raise if !p[:reader] || !p[:init] || p[:retry]
end
p=HistoryPaths.solve(empty:all,lost:["setter"])
raise unless p[:retry] && p[:state][:assigned].include?("unknown")
# A prior legitimate writer can differ from all current writers.
box=Struct.new(:value)
prior_box=box.new(1)
fresh_box=box.new("now")
raise unless [prior_box,fresh_box].map{|b|b.value.class}==[Integer,String]
