# frozen_string_literal: true
require "test_helper"
Dir.mktmpdir do |root|
  Shop.copy(root,database:true)
  runner = <<~APP
    Order.scope :visible_rows, -> { includes(:customer).preload(:line_items) }
    rows = [Order,Order.where(status: :pending).limit(20).offset(0)].map do |receiver|
      method = receiver.method(:visible_rows)
      raise unless receiver.visible_rows.klass == Order
      extra = begin
        receiver.visible_rows(nil).klass.name
      rescue ArgumentError => e
        [e.class.name,e.message]
      end
      {owner:method.owner.name,arity:method.arity,extra:extra}
    end
    File.write("results.json",JSON.generate(rows))
  APP
  output,status = Open3.capture2e(Shop::UNBUNDLED,RbConfig.ruby,"bin/rails","runner",runner,chdir:root,unsetenv_others:true)
  raise output unless status.success?
  rows = JSON.parse(File.read(File.join(root,"results.json")))
  puts JSON.generate(rows)
  raise unless rows.all? { _1["extra"].first == "ArgumentError" }
end
