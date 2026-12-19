# frozen_string_literal: true
require "test_helper"
Dir.mktmpdir do |root|
  Shop.copy(root,database:true)
  runner = <<~APP
    observed = [Customer.none,LineItem.none,[Order.new]].map do |collection|
      seen = []
      mapped = collection.map(&:gift_wrap?)
      collection.each { |record| seen << record.class.name }
      [mapped,seen]
    end
    raise unless observed == [[[],[]],[[],[]],[[false],["Order"]]]
    mutated = Customer.none
    mutated.send(:load_records,[Customer.new])
    raise unless mutated.map(&:class) == [Customer]
    File.write("yields.json",JSON.generate(observed:observed,mutated:mutated.map { |x| x.class.name }))
  APP
  output,status = Open3.capture2e(Shop::UNBUNDLED,RbConfig.ruby,"bin/rails","runner",runner,chdir:root,unsetenv_others:true)
  raise output unless status.success?
  puts File.read(File.join(root,"yields.json"))
end
