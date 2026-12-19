# frozen_string_literal: true
require "sigfactory/workspace"
require "sigfactory/receivers"
require "sigfactory/outline"
require_relative "fresh_names"
require "digest"
require "json"

class FreshInventory < Sigfactory::PlainShadows
  prepend FreshNames
end

Dir[ARGV.first+"/*"].sort.each do |dir|
  texts = Dir[dir+"/lib/**/*.rb"].sort.to_h { |name| [name.delete_prefix(dir+"/"),File.read(name)] }
  next unless texts.values.any? { _1.include?("define_method") || _1.include?("alias_method") }
  w = Sigfactory::Workspace.allocate
  hierarchy = w.send(:receivers,texts.values,Struct.new(:namespaces,:views).new([],[]))
  before,after = [Sigfactory::PlainShadows,FreshInventory].map do |klass|
    klass.new(texts,hierarchy).instance_variable_get(:@names)
  end
  wild = before.keys.select { _1.last.nil? }
  next if wild.empty?
  lost = wild-after.keys
  puts JSON.generate(gem:File.basename(dir),digest:Digest::SHA256.hexdigest(JSON.generate(texts)),
    wildcard_hosts:wild.size,all_hosts:wild.include?(["*",nil]),removed:lost.to_h { |k| [k.first,before[k]] },
    added:after.keys-before.keys)
end
