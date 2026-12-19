# frozen_string_literal: true
require "active_support"
require "active_support/cache"

# Protocol probes only. This never loads an application.
def fetch(store,key,bypass: false,&)
  return yield if bypass
  store.fetch(key,&)
rescue Errno::ENOENT
  yield
end

store = ActiveSupport::Cache::MemoryStore.new
arity = []
page = proc { |*args| arity << args.map { _1.class.name }; [[1],true] }
raise unless fetch(store,"k",bypass:true,&page) == [[1],true]
raise unless fetch(store,"k",&page) == [[1],true]
raise unless fetch(store,"k") { [[2],false] } == [[1],true]
raise unless arity == [[],["String","ActiveSupport::Cache::WriteOptions"]]
store.write("wrong",false)
raise unless fetch(store,"wrong",&page) == false
n = 0
result = fetch(store,"retry") do |*args|
  n += 1
  raise Errno::ENOENT if n == 1
  [args,false]
end
raise unless result == [[],false] && n == 2
puts [ActiveSupport::VERSION::STRING,arity,n].inspect
