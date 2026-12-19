require_relative "owner_capture"
require_relative "reader_owner"
dir=ARGV.first
plan="#{dir}/owner_plan.json"
root=File.expand_path("verification/targets/lobsters")
capture=-> { OwnerCapture.run(plan,root) }
before=capture.call
raise unless before[:tally]=={"site"=>20,"absent-or-ambiguous"=>37}
require_relative "attribute_probe"
rows=JSON.load_file(plan)
renamed=rows.map{|owner,*rest|[rest.last ? "Probe#{owner}" : owner,*rest]}
trial=OwnerCapture.capture(renamed,root)
p trial.tally
raise unless trial.count("generated-shape")==22
raise unless capture.call==before
extra=Module.new{def page = :shadow}
Search.prepend(extra)
changed=capture.call
diff=rows.each_index.select{|i|changed[:status][i]!=before[:status][i]}
raise unless diff.one? && rows[diff.first].first(2)==%w[Search page] && changed[:status][diff.first]=="owner"
File.write("#{dir}/capture_controls.json",JSON.pretty_generate({isolated:before,synthetic:trial.tally,shadow:changed}))
