require "prism"
require "digest"
require "json"
root="verification/targets/lobsters"
evidence={}
read=lambda do |path,digest|
  src=File.read("#{root}/#{path}")
  raise path unless Digest::SHA256.hexdigest(src)==digest
  evidence[path]=digest
  src
end
controller=read["app/controllers/search_controller.rb","c88bc4d3499fd321ecfc5b01206e0a44c4c7f7fca93ea3f01fef54990f6a8ebc"]
topic=read["app/models/topic.rb","2c664eb979c4504c41715916a5f59197799bea4d43180c5dd4e4090bd8055a79"]
schema=read["db/schema.rb","4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10"]
raise unless topic.include?("scope :base,") && topic.include?("scope :for_presentation,")
table=schema.split('create_table "topics",').fetch(1).split(/^  end/).first
raise unless table.include?('t.bigint "headline_id", null: false')
sites=[]
Prism.parse(controller).value.breadth_first_search do |node|
  next false unless Prism::IfNode===node && node.predicate.slice=="@search.what == :stories"
  node.statements.breadth_first_search do |send|
    next false unless Prism::CallNode===send && send.receiver&.slice=="@search.results"
    sites<<[send.name,send.location.start_line,send.slice]
    false
  end
  false
end
raise unless sites.size==2 && sites.any?{|_,_,s|s=="@search.results.map(&:headline_id)"} &&
  sites.any?{|n,_,s|n==:each && s.include?("votes[r.headline_id]")}
File.write("#{ARGV.first}/search_sites.json",JSON.pretty_generate({evidence:,sites:}))
