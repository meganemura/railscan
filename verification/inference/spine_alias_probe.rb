# frozen_string_literal: true
require "test_helper"
Dir.mktmpdir do |root|
  Shop.copy(root,database:true)
  runner = <<~APP
    holder = Class.new do
      def rows
        @rows ||= Order.none.to_a
      end
      def flags
        rows.map { |row| row.present? }
      end
    end.new
    ref = holder.rows
    raise unless ref.equal?(holder.rows) && holder.flags == []
    ref << Order.new
    raise unless holder.flags == [true]
    copy = ref.dup
    copy << nil
    raise unless holder.flags == [true]
    ref << nil
    raise unless holder.flags == [true,false]
    File.write("alias.json",JSON.generate(flags:holder.flags,classes:holder.rows.map { |r| r.class.name }))
  APP
  output,status = Open3.capture2e(Shop::UNBUNDLED,RbConfig.ruby,"bin/rails","runner",runner,chdir:root,unsetenv_others:true)
  raise output unless status.success?
  puts File.read(File.join(root,"alias.json"))
end
