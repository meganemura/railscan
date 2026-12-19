# frozen_string_literal: true
require "test_helper"
require_relative "memo_elements"
Dir.mktmpdir do |root|
  Shop.copy(root,database:true)
  runner = <<~APP
    class MemoClient
      def holder = self
      def rows = @rows ||= Order.none.to_a
      def flags = rows.map { |row| row.present? }
    end
    owners = [Order.new,nil].map { |record| record.method(:present?).owner.name }
    cases = JSON.parse(File.read("clients.json"))
    outputs = cases.map do |source|
      MemoClient.class_eval("def observe\\n" + source + "\\nend")
      MemoClient.new.observe
    end
    File.write("answers.json",JSON.generate(owners:owners,outputs:outputs))
  APP
  cases = ["copy = ref", "copy = ref.dup","copy = holder.rows","copy = ref; ref = ref.dup","copy = ref; copy = copy.dup"].map do |aliasing|
    "ref = holder.rows\nref << Order.new\n#{aliasing}\ncopy << nil\nholder.flags"
  end
  File.write(File.join(root,"clients.json"),JSON.generate(cases))
  output,status = Open3.capture2e(Shop::UNBUNDLED,RbConfig.ruby,"bin/rails","runner",runner,chdir:root,unsetenv_others:true)
  raise output unless status.success?
  data = JSON.parse(File.read(File.join(root,"answers.json")))
  boot = Digest::SHA256.hexdigest(runner+RUBY_DESCRIPTION+File.read(File.join(root,"Gemfile.lock"))+data["owners"].join)
  cases.zip(data["outputs"]).each do |source,flags|
    entry = {source:Digest::SHA256.hexdigest(source),boot:,closed:true,standard:true,owners:data["owners"],
             model:"Order",holder: :holder,reader: :rows,consumer: :flags}
    proof = MemoElements.solve(source,entry) or raise
    raise unless flags == (proof[:returns] == "::Array[bool]" ? [true,false] : [true])
    raise if MemoElements.solve(source,entry.merge(closed:false))
    puts JSON.generate(proof:,flags:)
  end
end
