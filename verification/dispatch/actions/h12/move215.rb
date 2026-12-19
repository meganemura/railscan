require "digest"
require "json"
root=ARGV.fetch(0)
held=ENV.fetch("HOLD","").split(",")
pins={"app/models/topic.rb"=>"2c664eb979c4504c41715916a5f59197799bea4d43180c5dd4e4090bd8055a79","app/controllers/mod/stories_controller.rb"=>"d6c1b384d8c79e7d2f1e29d77f80d467a9117930576a6108a3d94a252a8cc4f5"}
raise unless pins.all?{|file,h|Digest::SHA256.file("#{root}/#{file}").hexdigest==h}
body=File.read("tmp/pre215.rbs")
entry=%w[closed_merge_inputs persisted_story stable_dispatch]
topic=entry+%w[callback_8 no_nil_stories stable_topic_until_take]
tx=entry+%w[ordinary_transaction rollback_nil core_each]
unless held.intersect?(entry)
  body.sub!("def take: (untyped story, untyped action) ?{ (?) -> untyped } -> untyped","def take: (::Story story, ::String action) ?{ (?) -> untyped } -> ::Topic?")
  %w[merge! unmerge!].each do |name|
    body.sub!(/^  def #{name}: .*$/) do |line|
      input=name=="merge!" && !held.intersect?(topic) ? "(::Story & ::_PopulatedTopic)" : "::Story"
      line.sub!("untyped story","#{input} story")
      line.sub!(/ -> untyped$/, " -> (true | ::Array[::Story] | nil)") if name=="merge!" && !held.intersect?(tx)
      line
    end
  end
end
File.write("#{root}/sig/sigfactory/topic.rbs",body)
File.write("#{root}/move215-proof.json",JSON.pretty_generate({pins:,entry:,topic:,tx:,held:,merge:{150=>"save!",163=>"editor absent nil",164=>"each returns moved"},take:{184=>"original topic",191=>"ensure does not override"}}))
