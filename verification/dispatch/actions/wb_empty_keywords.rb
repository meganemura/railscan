require "json"
require "digest"
require "prism"
require "rbs"
root,full,base,out=ARGV
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
facts=JSON.parse(File.read(full+"/facts.json"))
counts={house_toolbar_button:7,house_toolbar_file_upload_button:1,book_part_create_button:3,leaf_item_tag:2,leaf_nav_tag:1}
sites=[]
inputs=facts.fetch("templates").map{|t|[t["path"],t["code"]]}
facts.fetch("inputs").fetch("files").each do |path,digest|
  next unless path.end_with?(".rb")
  next if path=="config/sigfactory.rb" && digest=="b1d975d272577708de37983284bb5cc567f7efb696ebfdcc6cf43dfdf4f5e2f6"
  src=File.binread(root+"/"+path)
  raise unless Digest::SHA256.hexdigest(src)==digest
  inputs<<[path,src]
end
inputs.each do |path,src|
  next unless src && counts.keys.any?{|key|src.include?(key.to_s)}
  prefix=path.end_with?(".erb") ? "def render_template\n" : ""
  tree=Prism.parse(prefix+src+(prefix.empty? ? "" : "\nend"))
  raise path unless tree.success?
  tree.value.breadth_first_search do |n|
    next false unless Prism::CallNode===n && counts.key?(n.name)
    args=n.arguments&.arguments || []
    raise unless !n.receiver && n.block.is_a?(Prism::BlockNode)
    expected={house_toolbar_button:[:string_node],house_toolbar_file_upload_button:[],book_part_create_button:[:call_node,:constant_read_node],leaf_item_tag:[:call_node],leaf_nav_tag:[:call_node]}
    raise unless args.map(&:type)==expected.fetch(n.name)
    sites<<[path,n.location.start_offset-prefix.bytesize,n.name]
    false
  end
end
raise unless sites.map(&:last).tally==counts
hold=ENV.fetch("HOLD","").split(",")
Dir.mkdir(out)
Dir.mkdir(out+"/action_text")
{"action_text/tag_helper"=>%i[house_toolbar_button house_toolbar_file_upload_button],
 "books_helper"=>[:book_part_create_button],"leaves_helper"=>%i[leaf_item_tag leaf_nav_tag]}.each do |file,names|
  rbs=File.read(base+"/"+file+".rbs")
  names.each do |name|
    next if hold.intersect?(["external_entry","dynamic_dispatch",name.to_s])
    prefix="  def #{name}: ("
    rows=rbs.lines.select{|line|line.start_with?(prefix) && !line.start_with?(prefix+"untyped")}
    raise unless rows.one?
    line=rows.first
    replacement=line.sub("**untyped","**bot")
    raise if replacement==line
    rbs.sub!(line,replacement)
  end
  RBS::Parser.parse_signature(rbs)
  File.write(out+"/"+file+".rbs",rbs)
end
File.write(out+".json",JSON.pretty_generate({boot:,sites:,hold:,verified:false,rename:false,
  requires:"analysis config adds no runtime entry, closed compiled views and Ruby entries, no forwarded or dynamic calls, unchanged helper lookup",
  interpretation:"empty rest only, no inhabited value inferred; do not count as a value gain"}))
