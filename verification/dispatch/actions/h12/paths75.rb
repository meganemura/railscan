load File.join(__dir__,"read73.rb")
require "digest"
root = ARGV.fetch(0)
held = ENV.fetch("HOLD","").split(",")
pins = %w[user comment story link application_helper].to_h do |name|
  file = "app/#{name.end_with?("_helper") ? "helpers" : "models"}/#{name}.rb"
  [file,Digest::SHA256.file("#{root}/#{file}").hexdigest]
end
raise unless pins.values == %w[
16190541aabeb5878a858240f672916995dc608d4d88dc4f23b75420e009c304
6f32e40e067bab28f1f251874563ea640ba2e877f5c2074807810723158f6020
5890f4292b35313b4af138340d70dc91de0772be1bb894213c6cce474d3dbbaa
b20557196b8b9745ddd167ecc10d3877fd61ea6e577235b235b9ae1fdd94df44
fe1e8010470fe0417487bcf12b3d24187d8f7fec2b9e086a915f8eb6334e32fb]
facts = []
%w[user comment story link application_helper].each do |model|
  dest = "#{root}/sig/sigfactory/#{model}.rbs"
  text = File.read(%w[link application_helper].include?(model) ? "tmp/pre-read73/#{model}.rbs" : dest)
  apply = lambda do |name,type,deps,args={}|
    deps = deps + ["standard_dispatch"]
    ok = !held.intersect?(deps)
    facts << {model:,name:,type:,deps:,args:,ok:}
    next unless ok
    text.sub!(/^  def #{Regexp.escape(name)}: .*$/) do |line|
      args.each { |k,v| line.sub!("untyped #{k}","#{v} #{k}") or raise name }
      line.sub!(/ -> (untyped|::Array\[untyped\])$/, " -> #{type}") or raise name
      line
    end or raise name
  end
  case model
  when "user"
    File.read("#{root}/app/models/user.rb").scan(/^    s\.boolean :(\w+), default: (true|false)$/).each do |field,default|
      next if text.include?("  def #{field}?:")
      deps = ["generated_predicates","#{field}?", "standard_dispatch"]
      ok = !held.intersect?(deps)
      facts << {model:,field:,default:,deps:,ok:,type:"bool"}
      next unless ok
      label = "  def #{field}: () -> untyped"
      text.sub!(label,label+"\n  def #{field}?: () -> bool") or raise field
    end
    %w[avatar_path avatar_url].each { |name| apply.call(name,"::String",%w[standard_image_helpers]) }
    %w[inbox_count mod_inbox_count].each { |name| apply.call(name,"::Integer",["ungrouped_count","stable_#{name}"]) }
    apply.call("roll_session_token","::String",%w[random_string])
    %w[check_session_token create_mailing_list_token create_rss_token].each { |name| apply.call(name,"::String?",%w[random_string]) }
    apply.call("is_heavy_self_promoter?","bool",%w[ungrouped_count numeric_thresholds])
  when "story","comment"
    apply.call("recreate_links","::Array[::Link]?",%w[ordinary_scan link_constructor standard_transaction closed_link_calls])
    apply.call("parsed_links","::Array[::Link]",%w[ordinary_scan link_constructor])
    apply.call("hider_count","::Integer",%w[array_size stable_hider_count]) if model == "story"
  when "link"
    %w[comment story].each do |kind|
      apply.call("self.recreate_from_#{kind}!","::Array[::Link]?",%w[ordinary_scan link_constructor standard_transaction closed_link_calls],{kind[0]=>"::#{kind.capitalize}"})
    end
  when "application_helper"
    apply.call("avatar_img","::String",%w[view_avatar_entries standard_image_helpers],{user:"::User",size:"::Integer"})
    apply.call("inline_avatar_for","::String?",%w[view_avatar_entries standard_image_helpers standard_link_to generated_predicates show_avatars?],{viewer:"::User?",user:"::User"})
  end
  File.write(dest,text)
end
File.write("#{root}/paths75-proof.json",JSON.pretty_generate({pins:,facts:}))
