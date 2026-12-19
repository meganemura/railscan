load File.join(__dir__,"fragment135.rb")
root = ARGV.fetch(0)
held = ENV.fetch("HOLD","").split(",")
file = "app/helpers/application_helper.rb"
src = File.read("#{root}/#{file}")
pin = Digest::SHA256.hexdigest(src)
raise unless pin == "fe1e8010470fe0417487bcf12b3d24187d8f7fec2b9e086a915f8eb6334e32fb"
facts = []
lines = []
{80=>"first",82=>"first",86=>"last",87=>"last"}.each do |line,name|
  read = "parsed.children.#{name}"
  offset = src.lines.take(line-1).join.bytesize + src.lines[line-1].byteindex(read)
  deps = %w[standard_node standard_fragment ordinary_dom stable_tree]
  # A normal earlier text call on the first child also witnesses a nonempty list.
  paths = [deps + %w[reparse_nonempty]]
  paths << deps + %w[nil_without_text] if line==82
  paths << deps + %w[nil_without_text] if line==87
  paths << deps + %w[standard_find_index nil_without_text] if line==86
  ok = paths.any? { |ds| !held.intersect?(ds) }
  facts << {line:,offset:,read:,paths:,ok:}
  lines << "#{offset}\t#{read}\tnonnull:::Nokogiri::XML::NodeSet" if ok
end
File.write("#{root}/bound137-proof.json",JSON.pretty_generate({file:,pin:,facts:,held:}))
File.write("#{root}/bound.tsv",[file,*lines].join("\n")+"\n\n"+src)
File.write("#{root}/prebound.tsv",File.read("tmp/pre-bound137.tsv"))
ARGV.replace([root,"prebound","bound"])
load File.join(__dir__,"merge_sites.rb")
