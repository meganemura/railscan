require_relative "forward_catalog"
app,out=ARGV
files={
  story: "models/story", comment: "models/comment", notice: "models/mod_notification",
  vote: "models/vote", job: "jobs/hotspot_index_job"
}
pins={
  story: "5890f4292b35313b4af138340d70dc91de0772be1bb894213c6cce474d3dbbaa",
  comment: "6f32e40e067bab28f1f251874563ea640ba2e877f5c2074807810723158f6020",
  notice: "bc3ebfa132c71a0d6295fcb1dfd43ca2ea978193c2cf53414bf39ead7870e53f",
  vote: "b23304fcfdc2b7eda975c7d1fca8a51ee234b3d0d5f8d0294284d50f3600ab77",
  job: "7a8b5912100a64f6065db4d352d633b63ccd05505c19481c8a671304a4a9ccde"
}
actual=files.transform_values { |path| Digest::SHA256.file("#{app}/app/#{path}.rb").hexdigest }
expected={
  "::Story#record_initial_upvote"=>["() -> nil",%i[story vote]],
  "::Comment#record_initial_upvote"=>["() -> (::HotspotIndexJob | false | nil)",%i[comment job]],
  "::Comment#update_score_and_recalculate!"=>["() -> (::HotspotIndexJob | false | nil)",%i[comment job]],
  "::Story#update_score_and_recalculate!"=>["() -> (::Array[::ModNotification] | nil)",%i[story notice]],
  "::ModNotification.notice_story"=>["(::Story) -> ::Array[::ModNotification]?",%i[notice]],
  "::ModNotification.notice!"=>["(::Comment | ::Story, ::String) -> ::Array[::ModNotification]",%i[notice]]
}
rows=Hash.new { |h,k| h[k]=[] }
RBS::Parser.parse_signature(File.read("#{out}/candidate.rbs")).last.each do |d|
  next unless d.respond_to?(:members)
  d.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
    key=d.name.to_s+(m.kind==:singleton ? "." : "#")+m.name.to_s
    next unless expected.key?(key)
    raise key if m.overloading? || !m.overloads.one?
    rows[key]<<m.overloads.first.method_type.to_s
  end
end
withdraw=lambda do |hashes,decls|
  expected.keys.reject do |key|
    sig,dependencies=expected.fetch(key)
    decls.fetch(key,[])==[sig] && dependencies.all? { |dep| hashes[dep]==pins.fetch(dep) }
  end
end
raise unless withdraw.call(actual,rows).empty?
mutations=pins.keys.to_h { |dep| [dep,withdraw.call(actual.merge(dep=>"changed"),rows)] }
raise unless mutations.transform_values(&:size)=={story:2,comment:2,notice:3,vote:1,job:2}
expected.each_key do |key|
  [[],rows[key]*2,["() -> ::Object"]].each do |replacement|
    raise unless withdraw.call(actual,rows.merge(key=>replacement))==[key]
  end
end
File.write("#{out}/tail.json",JSON.pretty_generate({source:pins,conditional:expected,withdrawn:mutations}))
puts "6 conditional rows, 5 source changes, 18 declaration changes"
