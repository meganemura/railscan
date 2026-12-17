# frozen_string_literal: true

require "json"
raise unless Rails.env.test?
observations = []
ActiveRecord::Base.while_preventing_writes do
  JSON.parse(File.read(ARGV.fetch(0))).select { _1["type"] }.each do |r|
    obj = r.fetch("owner").constantize.new
    name = r.fetch("name")
    ["1","1",1,true,false,nil,nil].each do |arg|
      value = obj.public_send(name,arg)
      cast = obj.public_send(name.delete_suffix("="))
      observations << {method:name,input:arg.class.name,output:value.class.name,read:cast.class.name,
                       valid:value.nil? || value.equal?(arg)}
    end
  end
end
File.open(ARGV.fetch(1),"wx") { _1.write(JSON.pretty_generate(observations)) }
p observations.map { _1[:valid] }.tally
raise unless observations.any? && observations.all? { _1[:valid] }
