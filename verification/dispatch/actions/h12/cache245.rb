require "json"
require "fileutils"
require_relative "inputs238"
root=ARGV.fetch(0)
sources,files,holds,pins=Inputs238.read(root,"verify230")
path="app/jobs/cache_page_job.rb"
key=[path,5,"::CachePageJob","perform",false]
abort unless holds.one?{|row|row.first==key}
needs=%w[stable_lookup ordinary_control no_noop std_file_path std_array_each glob_strings fileutils_body]
paths=%i[rm_f rm fu_list].map{|m| FileUtils.method(m).source_location}
sha=paths.map{|f,_| Digest::SHA256.file(f).hexdigest}.uniq
abort unless sha==["9c9647a87604446dffb72caec77d37d56d2836e41eab018abf12b1355a6c3c70"]
calls=files.find{|f|f["path"]==path}["calls"].select{|c|c.dig("start","line")==22}
abort unless calls.map{|c|c["method_decls"]}.sort==[["::Dir.glob"],["::FileUtils#rm_f"]]
held=ENV.fetch("HOLD","").split(",") & needs
body=File.read("tmp/pre245.rbs")
old="def perform: (untyped path) ?{ (?) -> untyped } -> untyped"
abort unless body.scan(old).one?
body.sub!(old,old.sub(/untyped$/,"::Array[::String]?")) if held.empty?
File.write("#{root}/sig/sigfactory/cache_page_job.rbs",body)
File.write("#{root}/cache245-proof.json",JSON.pretty_generate({key:,pins:,needs:,held:,paths:,sha:,calls:,normal:["status guard nil","path guard nil","rm_f -> rm -> fu_list.each -> Array[String]"]}))
