require "prism"
require "digest"
require "json"
out=ARGV.fetch(0)
held=ENV.fetch("HOLD","").split(",")
records=[]
sites={}
Dir.glob("#{out}/app/**/*.rb").sort.each do |file|
  src=File.read(file)
  path=file.delete_prefix("#{out}/")
  tree=Prism.parse(src)
  raise unless tree.success?
  tree.value.breadth_first_search do |m|
    if Prism::DefNode===m
      m.body&.breadth_first_search do |n|
        if Prism::LocalVariableWriteNode===n && n.value.slice=="[]"
          pin=Digest::SHA256.hexdigest(m.slice)
          label,dependencies=case pin
          when "a333dbe03509d93e57fab89aa10ab5abe77accb02bb1195832a756fba81f1be2"
            ["::String",%w[string_literals terminal_transfer]]
          when "abb1abf0b46d4d7d3be2c4c83e06670cf40801b9a3a8289e08b84f4252fcb76c","29ca7fbf8a0e58e448447e25baa5be394042b6cef8466aa6728d4086f158430e"
            ["::String",%w[string_literals string_plus]]
          when "bef53c74e34eb9e8fe449d7d5c43c6bf3f5cd3df0b98c371f28572e90313e76d"
            ["::String",%w[standard_slug_chain split_strings slice_zero_35]]
          when "26f66e5605ff78fc83913800d37294f2446588b5b8f37c02ffb2e3f36fe7aa97"
            ["::ModNotification::ActiveRecord_Relation",%w[of_stories of_comments flagged hotspot relation_or]]
          end
          needs=%w[ordinary_array closed_writes no_hidden_alias]+Array(dependencies)
          active=!!label && (needs & held).empty?
          offset=n.value.location.start_offset
          (sites[path]||=[])<<[offset,"[]",label].join("\t") if active
          uses=m.slice.lines.each_with_index.filter_map{|line,i|[m.location.start_line+i,line.strip] if line.match?(/\b#{Regexp.escape(n.name.to_s)}\b/)}
          records<<{path:,method:m.name,local:n.name,pin:,offset:,uses:,label:,needs:,active:,verified:false,reason:label ? (needs & held) : "unreviewed element or escape"}
        end
        false
      end
    end
    false
  end
end
File.write("#{out}/builders.tsv",sites.map{|path,rows|[path,*rows].join("\n")+"\n\n"+File.read("#{out}/#{path}")}.join("\0"))
File.write("#{out}/builders.json",JSON.pretty_generate(records))
p records.map{|r|[r[:local],r[:active]]}
