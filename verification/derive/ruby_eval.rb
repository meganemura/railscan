# frozen_string_literal: true
require "json"
require "open3"
require "rbs"
require "tmpdir"
require "timeout"

# Isolated projection of ②'s reader and copy. No application files executed.
class Coupon; end
class DiscountNotice
  attr_reader :record, :context
  def copy = record
end
raw = File.binread(__FILE__)[/^class DiscountNotice\n.*?^end\n/m]
raise unless DiscountNotice.instance_method(:copy).source_location.first == __FILE__
out = ARGV.fetch(0)
Dir.mkdir(out)
File.binwrite("#{out}/source.rb",raw)
name = DiscountNotice.name
fields = {record:Coupon.name}
sig = "class #{name}\n  attr_reader record: ::#{fields.fetch(:record)}?\n  def copy: () -> ::#{fields.fetch(:record)}?\nend\n"
File.binwrite("#{out}/candidate.rbs",sig)
RBS::Parser.parse_signature(sig)
def label(x)
  case x
  when Coupon then "coupon"
  when 0 then "zero"
  when "" then "empty"
  when nil then "nil"
  when true,false then x.to_s
  else raise x.inspect
  end
end
cases = []
expected = []
add = lambda do |ok,**fields_in|
  cases << {protocol:"ruby-eval/1",id:cases.size,field:"record".bytes,src:[],sig:[],dispatch:true,fieldBound:true,
    op:"certificate",input:"",observed:"",after:""}.merge(fields_in)
  expected << ok
end
cert = {src:File.binread("#{out}/source.rb").bytes,sig:File.binread("#{out}/candidate.rbs").bytes}
add.call(true,**cert)
add.call(false,**cert,dispatch:false)
add.call(false,**cert,fieldBound:false)
add.call(false,**cert,src:raw.sub("copy = record","copy = context").bytes)
add.call(false,**cert,sig:sig.delete("?").bytes)
add.call(false,**cert,src:raw.bytes+[255])
%w[record_next record_x record_ record_1 record_X record_context!].each do |field|
  add.call(%w[record_next record_x].include?(field),field:field.bytes,
    src:raw.gsub("record",field).bytes,sig:sig.gsub("record",field).bytes)
end
add.call(false,**cert,field:"record_next".bytes)
values = {unset:nil,nil:nil,true:true,false:false,zero:0,empty:"",coupon:Coupon.new}
values.each do |input,v|
  %w[read and or raise].each do |op|
    obj = DiscountNotice.allocate
    obj.instance_variable_set(:@record,v) unless input == :unset
    replacement = Coupon.new
    observed = begin
      label(obj.instance_exec do
        case op
        when "read" then copy
        when "and" then @record && (@record = replacement)
        when "or" then @record || (@record = replacement)
        when "raise" then @record && raise("probe")
        end
      end)
    rescue RuntimeError => e
      raise unless e.message == "probe"
      e.class.name
    end
    post = obj.instance_variable_defined?(:@record) ? label(obj.record) : "unset"
    add.call(true,op:op,input:input.to_s,observed:observed,after:post)
  end
end
add.call(false,op:"unsupported",input:"nil",observed:"nil",after:"nil")
add.call(false,op:"or",input:"false",observed:"coupon",after:"false")
add.call(false,op:"raise",input:"zero",observed:"nil",after:"zero")
runner = ["bash","#{__dir__}/joint_lean.sh"]
repeats = Integer(ENV.fetch("ROUNDS","1"))
raise unless (1..100).cover?(repeats)
cases = (cases * repeats).each_with_index.map { |q,i| q.merge(id:i) }
expected *= repeats
path = "#{out}/cases.json"
File.write(path,JSON.generate(cases))
def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
start = now
output,ok = Open3.capture2(*runner,path,"ruby")
raise output unless ok.success?
batch = JSON.parse(output)
batch_s = now-start
def validate(msg,i,ok)
  raise "bad response #{i}" unless msg == {"protocol"=>"ruby-eval/1","id"=>i,"ok"=>ok}
end
raise unless batch.size == cases.size
batch.each_with_index { |m,i| validate(m,i,expected.fetch(i)) }
start = now
Open3.popen2(*runner,"-","ruby") do |stdin,stdout,wait|
  stdin.sync = true
  cases.each_with_index do |q,i|
    stdin.puts(JSON.generate(q))
    raw_line = Timeout.timeout(30) { stdout.gets }
    validate(JSON.parse(raw_line),i,batch.fetch(i).fetch("ok"))
  end
  stdin.close
  extra = stdout.read
  success = wait.value.success?
  raise unless extra.empty? && success
end
report = {cases:cases.size,accepted:expected.count(true),batch:batch_s,stream:now-start}
File.write("#{out}/result.json",JSON.generate(report))
p report

if ENV["FAULTS"] == "1"
  [cases.first.merge(protocol:"unsupported"),cases.first.merge(id:1)].each do |bad|
    stdout,stderr,status = Open3.capture3(*runner,"-","ruby",stdin_data:JSON.generate(bad)+"\n")
    raise unless !status.success? && stdout.empty? && stderr.include?("protocol/id")
  end
  puts "bad protocol and id rejected"
end
