require "test_helper"
Dir.mktmpdir do |root|
  FileUtils.mkdir_p(File.join(root, "lib"))
  File.write(File.join(root, "probe.gemspec"), "Gem::Specification.new { |s| s.name = 'probe' }")
  File.write(File.join(root, "lib/probe.rb"), <<~'APP')
    class Transfers
      def bare = [1].each { break }
      def valued = [1].reverse_each { break "found" }
      def local
        x = [1].each { break }
        y = x
        y
      end
      def overwritten
        x = [1].each { break }
        x = 2
        x
      end
      def stored = @saved = [1].each { break "found" }
      def read = @saved
      def via_call = bare
      def member = [bare]
      def chain = valued.size
      def discarded
        [1].each { break }
        2
      end
      def nested = [1].each { [2].each { break } }
      def no_break = [1].each { next }
      def conditional(flag)
        temp = [1].each { break :seen if flag }
        temp
      end
      def with_return
        [1].each { return 7 }
      end
      def identity(x) = x
      def head = [1,"last"].each { |item| break item }
      def tail = [1,"last"].reverse_each { |item| break item }
      def nil_tail = [1,nil].reverse_each { |item| break item }
      def boxed = [tail]
      def unpack = [[1,2]].each { |item| break item }
      def argument = identity([1].each { break "found" })
    end
  APP
  status, _, err = Shop.sigfactory(root, "init")
  raise err unless status.zero?
  File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.types_from_bodies = true\n")
  status, _, err = Shop.sigfactory(root, "rbs")
  raise err unless status.zero?
  if ENV["REPLAY"]
    require_relative "break_replay"
    BreakReplay.run(root)
  end
  results = JSON.parse(File.read(File.join(root, ".sigfactory/results.json")))
  require File.join(root,"lib/probe.rb")
  instance = Transfers.new
  if ENV["CLIENT"]
    errors = {}
    {41=>[:valued,[],:upcase],42=>[:valued,[],:abs],43=>[:bare,[],:upcase],
     44=>[:overwritten,[],:abs],45=>[:overwritten,[],:upcase],46=>[:nested,[],:first],
     47=>[:nested,[],:upcase],48=>[:identity,["x"],:upcase],49=>[:identity,["x"],:abs],
     50=>[:conditional,[false],:upcase],51=>[:argument,[],:upcase],52=>[:argument,[],:abs],
     53=>[:itself,[],:unknown_api]}.each do |line,(method,args,member)|
      value = instance.public_send(method,*args)
      begin
        value.public_send(member)
      rescue NoMethodError => e
        raise unless e.name == member && e.receiver.equal?(value)
        errors[line] = member
      end
    end
    puts JSON.generate(errors:)
  end
  values = {read:[instance.read],conditional:[instance.conditional(true),instance.conditional(false)]}
  %i[bare valued local overwritten stored via_call member chain discarded nested no_break with_return argument head tail nil_tail boxed unpack].each do |name|
    values[name] = [instance.public_send(name)]
  end
  values[:read] << instance.read
  values[:@saved] = values[:read]
  shape = lambda { |v| Array === v ? "::Array[#{v.map { shape.call(_1) }.uniq.join(" | ")}]" : (v.nil? ? "nil" : "::#{v.class}") }
  observed = values.transform_values { |xs| xs.map { shape.call(_1) } }
  puts JSON.generate(results:,observed:,source:File.read(File.join(root,"lib/probe.rb")))
end
