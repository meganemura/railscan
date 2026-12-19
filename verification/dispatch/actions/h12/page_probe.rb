require "active_support"
require "active_support/cache"
require "prism"
require "ostruct"
file=File.read("#{ARGV.fetch(0)}/app/controllers/topics_controller.rb")
method=Prism.parse(file).value.breadth_first_search{|n|Prism::DefNode===n && n.name==:get_from_cache}
class Rails
  def self.env = OpenStruct.new(development?:false)
  def self.cache = @store ||= ActiveSupport::Cache::MemoryStore.new
end
class ExamplePage
  def page = 1
  def filtered_tags = []
  def bypass! = @user=true
end
ExamplePage.class_eval(method.slice)
x=ExamplePage.new
args=[]
raise unless x.get_from_cache(hidden:true){|*a|args<<a.size;[[:first],false]}==[[:first],false]
raise unless x.get_from_cache(hidden:true){raise "hit failed"}==[[:first],false]
Rails.cache.write("topics hidden=true page=1", :stale)
raise unless x.get_from_cache(hidden:true){raise "hit failed"}==:stale
x.get_from_cache(other:true){|*a|args<<a.size;raise Errno::ENOENT if a.any?;[[],false]}
x.bypass!
x.get_from_cache(hidden:true){|*a|args<<a.size}
raise unless args==[2,2,0,0]
p args
