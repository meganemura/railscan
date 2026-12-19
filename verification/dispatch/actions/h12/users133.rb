require "digest"
require "json"
root = ARGV.fetch(0)
held = ENV.fetch("HOLD","").split(",")
file = "app/helpers/users_helper.rb"
src = File.read("#{root}/#{file}")
pin = Digest::SHA256.hexdigest(src)
raise unless pin=="beaffe905287d8a5975baf1dee5fe092f1465a43c8b59cf6eebab23691833d32"
texts = %w[user users_helper application_helper].to_h { |f| [f,File.read("tmp/pre-users133/#{f}.rbs")] }
user,helper,app = texts.values
rules = {
 "most_common_story_tag"=>%w[tag_scope relation_first standard_arel],
 "capture"=>%w[output_buffer standard_capture standard_link_to concat_writes],
 "tag_link"=>%w[view_tag_link application_helper_included stable_lookup],
 "inputs"=>%w[view_only ordinary_user_args]
}
ok = rules.transform_values { |deps| !held.intersect?(deps) }
if ok["most_common_story_tag"]
  user.sub!(/(def most_common_story_tag: .* -> )untyped$/) { $1+"::Tag?" } or raise
end
if ok["inputs"]
  helper.gsub!(/^(  def (?:comments_posted_content|stories_submitted_content|self_or_mod): .*?)$/) do |line|
    line.gsub("untyped user","::User? user").gsub("untyped showing_user","::User showing_user")
  end
  helper.gsub!(/(def (?:styled_user_link|user_karma): \()untyped user/) { $1+"::User user" }
  helper.sub!("you: untyped, user: untyped","you: ::User?, user: ::User") or raise
  helper.sub!(/(def self_or_mod: .* -> )untyped$/) { $1+"bool?" } or raise
  app.sub!("def tag_link: (untyped tag","def tag_link: (::Tag tag") if ok["tag_link"]
end
if ok["capture"]
  helper.gsub!(/(def (?:comments_posted_content|stories_submitted_content): .* -> )untyped$/) { $1+"::String" }
end
if !held.include?("tag_builder")
  helper.sub!(/(def you_invited: .* -> )untyped$/) { $1+"::String?" } or raise
end
lines = []
iface = ""
if ok["tag_link"]
  offset = src.byteindex("tag_link(tag)")
  lines << "#{offset}\thost:tag_link\t::_HostTagLink"
  iface = "interface ::_HostTagLink\n  def tag_link: (::Tag) -> ::String\nend\n"
end
texts.each { |name,text| File.write("#{root}/sig/sigfactory/#{name}.rbs",text) }
File.write("#{root}/sig/users133.rbs",iface)
File.write("#{root}/users133-proof.json",JSON.pretty_generate({file:,pin:,rules:,ok:,held:}))
File.write("#{root}/users.tsv",[file,*lines].join("\n")+"\n\n"+src)
File.write("#{root}/preusers.tsv",File.read("tmp/pre-users133.tsv"))
ARGV.replace([root,"preusers","users"])
load File.join(__dir__,"merge_sites.rb")
