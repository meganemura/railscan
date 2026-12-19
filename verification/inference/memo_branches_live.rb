# frozen_string_literal: true
require "test_helper"
require_relative "memo_elements"
Dir.mktmpdir do |root|
  Shop.copy(root,database:true)
  cases = ["", " if @flag", " unless @flag"].map do |condition|
    "ref = holder.rows\nref << Order.new\ncopy = ref.dup\ncopy = ref if @flag\ncopy << nil#{condition}\nholder.flags"
  end
  File.write(File.join(root,"clients.json"),JSON.generate(cases))
  runner = <<~APP
    class MemoClient
      def initialize(flag) = @flag = flag
      def holder = self
      def rows = @rows ||= Order.none.to_a
      def flags = rows.map { |row| row.present? }
    end
    owners = [Order.new,nil].map { |record| record.method(:present?).owner.name }
    outputs = JSON.parse(File.read("clients.json")).map do |source|
      MemoClient.class_eval("def observe\\n" + source + "\\nend")
      [true,false].map { |flag| MemoClient.new(flag).observe }
    end
    File.write("answers.json",JSON.generate(owners:owners,outputs:outputs))
  APP
  output,status = Open3.capture2e(Shop::UNBUNDLED,RbConfig.ruby,"bin/rails","runner",runner,chdir:root,unsetenv_others:true)
  raise output unless status.success?
  data = JSON.parse(File.read(File.join(root,"answers.json")))
  boot = Digest::SHA256.hexdigest(runner+RUBY_DESCRIPTION+File.read(File.join(root,"Gemfile.lock"))+data["owners"].join)
  cases.zip(data["outputs"]).each do |source,flags|
    entry = {source:Digest::SHA256.hexdigest(source),boot:,closed:true,standard:true,owners:data["owners"],
             model:"Order",holder: :holder,reader: :rows,consumer: :flags,stable_guards:[:@flag]}
    proof = MemoElements.solve(source,entry) or raise
    paths = proof[:alternatives].to_h { [_1[:conditions][:@flag],_1[:types]] }
    raise unless flags == [true,false].map { |key| paths.fetch(key).include?("nil") ? [true,false] : [true] }
    raise if MemoElements.solve(source,entry.merge(stable_guards:[]))
    p [proof[:returns],flags]
  end
end
