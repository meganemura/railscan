require "json"
require "digest"
require "prism"
app,out=ARGV
fields=JSON.load_file("#{out}/parser.json").select{|f|f["writes"].empty?}
raise unless fields.map{|f|f["name"]}.sort==%w[latest_comment_id rejection_comment stories_count]
schema=File.read("#{app}/db/schema.rb")
raise unless Digest::SHA256.hexdigest(schema)=="4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10"
tables={"::Tag"=>"tags","::Story"=>"stories","::HatRequest"=>"hat_requests"}
effects=[]
fields.each do |f|
  table=tables.fetch(f["owner"])
  body=schema.split(%(create_table "#{table}",)).fetch(1).split(/^  end/).first
  raise if body.include?(f["name"])
  body.scan(/^    t\.(?!index)\w+ "(\w+)"/).flatten.each{|k|effects<<{owner:f["owner"],name:k}}
end
seen=[]
inventory={}
Dir.chdir(app) do
  Dir["app/**/*","extras/**/*.rb","lib/**/*.rb"].sort.each do |file|
    next unless File.file?(file)
    src=File.binread(file)
    inventory[file]=Digest::SHA256.hexdigest(src)
    if file.end_with?(".rb")
      ast=Prism.parse(src)
      raise file unless ast.success?
      ast.value.breadth_first_search do |n|
        key=case n
        when Prism::CallNode then n.name.to_s.delete_suffix("=") if n.name.to_s.match?(/\A\w+=\z/)
        when Prism::InstanceVariableWriteNode then n.name.to_s.delete_prefix("@")
        else n.write_name.to_s.delete_suffix("=") if n.respond_to?(:write_name)
        end
        effects<<{owner:nil,name:key} if key
        false
      end
    end
    src.lines.each_with_index do |line,i|
      fields.each do |f|
        key=f["name"]
        next unless line.match?(/\b#{key}\b/)
        role=if file==f["path"] && line.include?(":#{key}")
          "declaration"
        elsif key=="stories_count" && (line.match?(/\bTopic.new\(.*stories_count:/))
          effects<<{owner:"::Topic",name:key}
          "Topic"
        elsif key=="stories_count" && (%w[app/models/domain.rb app/models/origin.rb app/models/topic.rb].include?(file) ||
          (file.start_with?("app/views/") && line.match?(/(origin|domain|topic)\.stories_count\b/)))
          "other owner"
        else raise "#{file}:#{i+1}"
        end
        seen<<[file,i+1,key,role,line.strip]
      end
    end
  end
end
raise unless seen.count{|x|x[3]=="declaration"}==3
p [inventory.size,seen.size,effects.uniq.size]
File.write("#{out}/unwritten.json",JSON.generate(fields.map{|f|f.slice("owner","name")}))
File.write("#{out}/effects.json",JSON.generate(effects.uniq))
File.write("#{out}/frame_source.json",JSON.pretty_generate({inventory:,seen:}))
