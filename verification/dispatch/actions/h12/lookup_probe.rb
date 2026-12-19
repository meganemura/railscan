require "active_support"
require "active_support/core_ext/string/inflections"
require "active_support/testing/constant_lookup"
require "digest"
require "json"
probe=Object.new.extend(ActiveSupport::Testing::ConstantLookup::ClassMethods)
LookupExample="text"
raise unless probe.determine_constant_from_test_name("LookupExampleTest"){true}=="text"
raise unless probe.determine_constant_from_test_name("LookupExampleTest"){|x| Class===x}.nil?
raise unless probe.determine_constant_from_test_name("LookupExampleTest"){break :other}==:other
override=JSON.parse(File.read(ARGV.fetch(0)))["owners"].map{|o|o.fetch("source")}.find{|s|Digest::SHA256.hexdigest(s)=="0e1fcc877f8559fbfdea89997c2cbde4bcf8431424737d930dbbdd9ef3815b20"}
raise unless override
mod=Module.new
mod.module_eval(override)
probe.extend(mod)
values=[Enumerable,:other]
probe.define_singleton_method(:described_class){values.shift}
raise unless probe.determine_constant_from_test_name("ignored"){|c|Module===c && !(Class===c)}==:other
puts "ordinary lookup, refusal, nonlocal exit and unstable repeated read checked"
