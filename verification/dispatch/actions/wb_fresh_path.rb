require "json"
require "digest"
require "fileutils"
require "rbs"
root,full,base,out=ARGV
raise if File.exist?(out)
facts=File.read(full+"/facts.json")
raise unless Digest::SHA256.hexdigest(facts)=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
models=JSON.parse(facts).dig("inputs","files").select{|p,_|p.start_with?("app/models/") && p.end_with?(".rb")}
raise unless models.size==45
models.each{|p,h|raise p unless Digest::SHA256.file(File.join(root,p)).hexdigest==h}
src=File.read(base+"/demo_content.rbs")
raise unless Digest::SHA256.hexdigest(src)=="fff7a4617bbbf127312b288e19338f712cd86611d89f26a4a84d14b3aa109574"
edge=%w[Page.new Book.press Hash.merge Leaf.create! delegated_type insert_at_default_position create_in_search_index rebalance_positions role_stable]
inverse=edge+%w[inverse_of attach_images update! no_reassignment no_delete no_reset]
rows=edge+%w[persisted_parent fresh_partition closed_writers scoped_relation no_delete no_reassignment target_visible iteration_stable private_entry]
hold=ENV.fetch("HOLD","").split(",")
raise unless (hold-inverse-rows).empty?
result=(edge & hold).empty?
consumer=(inverse & hold).empty?
if consumer
  raise unless src.sub!(/(def self\.load_markdown_page: .* -> )untyped$/){$1+"::Page"}
end
scoped=ENV["CLOSED_ROWS"]=="1" && (rows & hold).empty?
if scoped
  raise unless src.sub!("def self.localize_ref_links: (untyped page,","def self.localize_ref_links: (::Page page,")
end
RBS::Parser.parse_signature(src)
FileUtils.mkdir_p(out)
File.write(out+"/demo_content.rbs",src)
File.write(out+".json",JSON.pretty_generate({models:models,sites:{35=>edge,27=>inverse,31=>rows},scoped:scoped,result:result,
  emit:consumer,held:hold,requires:"ordinary closed dispatch, successful single creation with the supplied Page, no role changes by callbacks, visible inverse association through attachment updates, no concurrent changes or stale negative cache; scoped iteration requires fresh persisted parent, closed population and visible targets through every yield",
  verified:false,rename:false}))
