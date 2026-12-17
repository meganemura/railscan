# frozen_string_literal: true
require_relative "branch_returns"
require "tmpdir"
require "fileutils"

Dir.mktmpdir do |root|
  bodies = {
    label: "name", safe: "parent&.name", normal: "name.to_s", maybe: "name&.to_s",
    tags: 'children.pluck(:name).join(", ")', uncertain: "children.count", cycle: "cycle",
    shadow: "name", unknown: "name.reverse", raw: "children.pluck(:name)"
  }
  path = "#{root}/app/models"
  FileUtils.mkdir_p(path)
  source = "class Box\n" + bodies.map { |name,body| "  def #{name} = #{body}\n" }.join + "end\n"
  File.write("#{path}/box.rb",source)
  methods = bodies.keys.each_with_index.to_h do |name,i|
    [name.to_s,{"original"=>name.to_s,"owner"=>"Box","line"=>i+2,"sha"=>Digest::SHA256.hexdigest(source)}]
  end
  boot = {"Box"=>{"methods"=>methods}}
  rows = {"name"=>"::String?","parent"=>"::Box?","children"=>"::Box::ActiveRecord_Associations_CollectionProxy",
          "shadow"=>"::String?"}.map do |name,type|
    {"owner"=>"Box","name"=>name,"kind"=>type.include?("Box") ? "association" : "column","observed"=>{},"type"=>type}
  end
  boot["Box"]["rails"] = "8"
  rows[2].merge!("site"=>{"sha"=>"a"},"deps"=>["Box"])
  groups = []
  run = -> { RailsFacts::BranchReturns.new(root,boot,{"mode"=>"boot","rows"=>rows},groups).run.to_h { [_1[:key].last,_1[:type]] } }
  raise unless run.call == {"label"=>"::String?","safe"=>"::String?","normal"=>"::String","maybe"=>"(::String)?","tags"=>"::String"}
  rows.first.delete("type")
  raise unless run.call == {"tags"=>"::String"}
  groups << {"owner"=>"Box","name"=>"children","target"=>"Box","groups"=>1,"rails"=>"8","site"=>{"sha"=>"a"}}
  raise if run.call.key?("uncertain")
  groups.first["groups"] = 0
  raise unless run.call["uncertain"] == "::Integer"
  groups.first["site"]["sha"] = "b"
  raise if run.call.key?("uncertain")
end
