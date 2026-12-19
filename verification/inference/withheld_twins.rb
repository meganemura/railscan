# frozen_string_literal: true
require "test_helper"
# Research only: assume standard immediate send and exact private def
# arity. Keep handles, spreads, keywords and all other openings.
module ZeroPassed
  def opening(method,by_name,calls,names,any_receiver:false)
    if !any_receiver && method.name != "initialize" && method.parameters.any? { _1.kind == "req" }
      names = names.reject { _1.how == "dynamic" && _1.passes == 0 }
    end
    super(method,by_name,calls,names,any_receiver:)
  end
end
Sigfactory::Parameters.singleton_class.prepend(ZeroPassed) if ENV["ZERO"] == "1"

cases = {
  "EmptySend"=>"send(key)", "OneSend"=>"send(key, 'bad')",
  "SplatSend"=>"send(*key)", "HandleSend"=>"method(key).call('bad')",
  "DirectSend"=>"self.__send__(key)", "DoubleSend"=>"send(key); send(key, 'bad')",
  "KeywordSend"=>"send(key, a: 1)", "NoneSend"=>"key"
}
src = cases.map do |klass,expr|
  <<~CODE
    class #{klass}
      def known = take(1)
      def hidden(key) = (#{expr})
      private
      def take(value) = value
    end
  CODE
end.join
src << <<~'CODE'
  class Escaped
    def add(x)
      values.itself << x
    end
    def last = values.last
    private
    def values = @values ||= [nil]
  end
  class Preserved
    def add(x)
      values.dup << x
    end
    def last = values.last
    private
    def values = @values ||= [nil]
  end
  class EmptyRead
    attr_reader :label
    def initialize = @label = "set"
    def self.raw = allocate
    def read = @label
  end
CODE
Dir.mktmpdir do |root|
  FileUtils.mkdir_p(File.join(root,"lib"))
  File.write(File.join(root,"probe.gemspec"),"Gem::Specification.new { |s| s.name = 'probe' }")
  File.write(File.join(root,"lib/probe.rb"),src)
  status,_,err = Shop.sigfactory(root,"init")
  raise err unless status.zero?
  File.write(File.join(root,"config/sigfactory.rb"),"Sigfactory.types_from_bodies = true\n")
  status,_,err = Shop.sigfactory(root,"rbs")
  raise err unless status.zero?
  rows = Dir[root+"/sig/sigfactory/**/*.rbs"].sort.filter_map do |file|
    text = File.read(file)
    found = text.lines.grep(/def (take|last|read):|@label:/).map(&:strip)
    [File.basename(file),found] if found.any?
  end
  typed = rows.select { |_,s| s.first.include?("take: (::Integer value)") }.map(&:first)
  expected = %w[none_send.rbs]
  expected += %w[direct_send.rbs empty_send.rbs] if ENV["ZERO"] == "1"
  raise typed.inspect unless typed.sort == expected.sort && rows.size == 11
  puts JSON.generate(rows.to_h)
end
scope = Module.new
scope.module_eval(src)
%w[EmptySend DirectSend].each do |klass|
  begin
    scope.const_get(klass).new.hidden(:take)
    raise "missing argument was accepted"
  rescue ArgumentError
  end
end
%w[OneSend HandleSend].each { |klass| raise unless scope.const_get(klass).new.hidden(:take) == "bad" }
raise unless scope.const_get(:SplatSend).new.hidden([:take,"bad"]) == "bad"
raise unless scope.const_get(:KeywordSend).new.hidden(:take) == {a:1}
raise unless scope.const_get(:EmptyRead).raw.read.nil?
%w[Escaped Preserved].zip([42,nil]).each do |name,expected|
  item = scope.const_get(name).new
  item.add(42)
  raise unless item.last == expected
end
