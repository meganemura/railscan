# frozen_string_literal: true

require_relative "derive"
require "tmpdir"
Dir.mktmpdir do |root|
  Dir.mkdir("#{root}/app")
  Dir.mkdir("#{root}/db")
  File.write("#{root}/db/schema.rb","")
  source = "class Port < ApplicationRecord\n def self.ready = where(ready: true)\nend"
  File.write("#{root}/app/port.rb",source)
  old = {"original"=>"ready","line"=>2,"sha"=>Digest::SHA256.hexdigest(source)}
  [old, old.merge("file"=>"/tmp/app/port.rb")].each_with_index do |runtime,i|
    boot = {"Port"=>{"methods"=>{"self.ready"=>runtime}}}
    dest = "#{root}/out#{i}"
    job = RailsFacts::Derive.new(root,boot)
    job.run
    job.write(dest)
    row = JSON.parse(File.read("#{dest}/relation_methods.json")).fetch(0)
    raise unless i.zero? ? row["reason"] == "origin" : row["type"] == "::Port::ActiveRecord_Relation"
  end
end
