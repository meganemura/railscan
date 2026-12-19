# frozen_string_literal: true
require "test_helper"
Dir.mktmpdir do |root|
  Shop.copy(root,database:true)
  runner = <<~APP
    relations = [Order.where(status: :pending),Customer.new.orders]
    rows = relations.product([:limit,:offset]).map do |receiver,name|
      result = receiver.public_send(name,1)
      raise unless result.klass == Order
      {receiver:receiver.class.name,method:name,owner:receiver.method(name).owner.name,
       result:result.class.name,same:result.is_a?(receiver.class)}
    end
    File.write("results.json",JSON.generate(rows))
  APP
  output,status = Open3.capture2e(Shop::UNBUNDLED,RbConfig.ruby,"bin/rails","runner",runner,chdir:root,unsetenv_others:true)
  raise output unless status.success?
  rows = JSON.parse(File.read(File.join(root,"results.json")))
  puts JSON.generate(rows)
  raise unless rows.map { _1["same"] } == [true,true,false,false]
end
