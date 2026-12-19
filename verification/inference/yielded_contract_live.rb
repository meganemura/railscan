# frozen_string_literal: true
require "active_support"
require "active_support/cache"
require "active_support/cache/memory_store"

def store(cache)
  value = yield
  cache.write("k",value,unless_exist:true)
end
cache = ActiveSupport::Cache::MemoryStore.new
raise unless store(cache) { 1 } == true
raise unless store(cache) { 2 } == false
raise unless store(cache) { break :escape } == :escape
class ErrorBackend < ActiveSupport::Cache::MemoryStore
  private
  def write_entry(*) = nil
end
raise unless store(ErrorBackend.new) { 1 }.nil?
puts "memory success true; collision false; simulated error nil; break :escape bypasses write"
