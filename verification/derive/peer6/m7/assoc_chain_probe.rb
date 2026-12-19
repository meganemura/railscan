require_relative "association"
dir = ARGV.fetch(0)
raise unless Digest::SHA256.file("#{dir}/assoc_chain_sources.json").hexdigest == "05ab40b913cf19acb8f31cf61ed73327ae9e8635d99cccaab4dc19c27268eb9f"
ActiveRecord::Base.connection.add_column(:categories,:category,:string)
Category.reset_column_information
Story.attr_accessor :topic_change_action, :short_id, :title
JSON.load_file("#{dir}/assoc_chain_sources.json").each do |_,slots,body,_|
  (owner,_,_),path,_,(line,_,_),_ = JSON.parse(slots.first)
  Object.const_get(owner).class_eval(body,path,line)
end
raise unless Topic.instance_method(:headline).super_method.owner == Topic.send(:generated_association_methods)
story,topic = Story.new,Topic.new
raise unless story.headline.equal?(story) && topic.headline.nil?
raise if story.headline? || story.subhead?
topic.headline = story
raise unless topic.headline.equal?(story) && story.topic.equal?(topic)
story.short_id = "short"
story.title = "name"
raise unless topic.merged_into_action == "merged into short (name)"
other = Topic.new
story.topic = other
raise unless topic.headline.equal?(story) && story.topic.equal?(other)
raise unless topic.take(story,"action").equal?(other)
raise unless story.topic_change_action.nil? && story.topic.equal?(topic)
def story.save! = raise(ActiveRecord::RecordInvalid.new(self))
begin
  topic.take(story,"action")
  raise "expected failure"
rescue ActiveRecord::RecordInvalid
  raise unless story.topic_change_action.nil?
end
tag = Tag.new
raise unless tag.category_name.nil? && tag.public_send(:category_name=,"missing").nil?
c = Category.create!(category: "category")
raise unless tag.public_send(:category_name=,"category") == c
raise unless (tag.category_name = "category") == "category" && tag.category_name == "category"
puts "source slices replayed"
