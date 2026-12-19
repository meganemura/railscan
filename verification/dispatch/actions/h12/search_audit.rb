require "json"
a,b=ARGV.map{|path|JSON.parse(File.read(path)).fetch("files")}
diagnostics=lambda{|files|files.flat_map{|f|Array(f["diagnostics"]).map{|d|[f["path"],d]}}}
base=diagnostics.call(a)
trial=diagnostics.call(b)
changed=0
trial.each do |path,d|
  next unless path=="app/models/search.rb" && d.dig("context","self_type")=="::Search[W, O]"
  changed+=1
  d["context"]["self_type"]="::Search"
end
raise "unexplained diagnostic change" unless base.tally==trial.tally
raise unless changed==6
search=b.find{|f|f["path"]=="app/controllers/search_controller.rb"}
constructors=search["calls"].select{|r|r["method_decls"]==["::Search.new"]}
raise unless constructors.size==2 && constructors.all?{|r|r["return_type"]=="::Search[(:stories | :comments), (:newest | :relevance | :score)]"}
puts "#{changed} generic self contexts changed; all other diagnostic fields equal"
