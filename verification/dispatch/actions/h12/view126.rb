require "prism"
require "json"
require "digest"
root = ARGV.fetch(0)
held = ENV.fetch("HOLD","").split(",")
file = "app/helpers/application_helper.rb"
src = File.read("#{root}/#{file}")
pin = Digest::SHA256.hexdigest(src)
raise unless pin=="fe1e8010470fe0417487bcf12b3d24187d8f7fec2b9e086a915f8eb6334e32fb"
text = File.read("tmp/pre-view126.rbs")
contracts = %w[image_tag content_tag raw pluralize link_to class_names number_to_human user_path tag_path]
sites = Hash.new { |h,k| h[k]=[] }
Prism.parse(src).value.statements.body.first.body.body.grep(Prism::DefNode).each do |n|
  n.breadth_first_search do |c|
    if Prism::CallNode === c && !c.receiver && contracts.include?(c.name.to_s)
      sites[c.name.to_s] << [n.name,c.location.start_offset]
    end
    false
  end
end
active = sites.select do |name,reads|
  !held.intersect?(["standard_view",name]+reads.map { |m,_| "view_#{m}" })
end
if ENV["GLOBAL_VIEW"]=="1" && !active.empty?
  text.sub!("module ::ApplicationHelper\n","module ::ApplicationHelper : ::_ViewCalls126\n") or raise
  text << "\ninterface ::_ViewCalls126\n"
  active.each_key { |name| text << "  def #{name}: (*untyped, **untyped) -> ::String\n" }
  text << "end\n"
end
{"divider_tag"=>"content_tag","how_long_ago_label"=>"content_tag","how_long_ago_link"=>"content_tag","tag_link"=>"link_to","link_to_different_page"=>"link_to","upvoter_score"=>"number_to_human"}.each do |name,call|
  next unless sites.fetch(call).any? { |m,_| m.to_s==name }
  next if held.intersect?(["standard_view",call,"view_#{name}","no_shadow_#{call}"])
  text.sub!(/(def #{name}: .* -> )untyped$/) { $1+"::String" }
end
File.write("#{root}/sig/sigfactory/application_helper.rbs",text)
File.write("#{root}/view126-proof.json", JSON.pretty_generate({file:,pin:,sites:,active:,held:,excluded:%w[render tag]}))
