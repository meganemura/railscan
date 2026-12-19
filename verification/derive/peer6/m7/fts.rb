require "json"
require "digest"
app,base,out=ARGV
read = lambda do |name,sha|
  raw = File.read("#{base}/#{name}.json")
  raise unless Digest::SHA256.hexdigest(raw)==sha
  JSON.parse(raw)
end
sites,flags=read.call("ledger","28d1337165939042a9c44ff99961cfd75c22a45304ab6fdd988f08c3be35bc5f")
calls=read.call("samples","7837176b32828b1087429931ce9feeddd4e04350c52bce79a46e5324b676303a").last(88)
File.readlines("#{__dir__}/fts.sha256").each do |line|
  sha,path=line.split
  raise path unless Digest::SHA256.file("#{app}/#{path}").hexdigest==sha
end
selected=sites.each_index.select do |i|
  path,_,name,_,args=sites[i]
  next unless %w[app/views/books/searches/_result.html.erb app/views/searches/show.json.jbuilder].include?(path)
  next unless %w[sanitize_search_result search_result_text].include?(name)
  raise unless !flags.last[i] && args.one? && %w[leaf.title_match leaf.content_match].include?(args.first[1])
  raise unless calls[i]["actual"]==[{"key"=>"0","tags"=>[]}]
  true
end
raise unless selected.size==6
File.write(out,JSON.generate([calls,[selected,flags.last]]))
