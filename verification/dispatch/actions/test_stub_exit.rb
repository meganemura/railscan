require "digest"
src="tmp/mocha1719/argument_iterator.rb"
raise unless Digest::SHA256.file(src).hexdigest=="faf2a505a07f9a6eb792edceba202d2eea2c52522d6ff3828dfaf27ae73107af"
require File.expand_path(src)
def replay(input,events,raise_inside:false)
  outer=nil
  Mocha::ArgumentIterator.new(input).each do |name,*|
    inner=nil
    Mocha::ArgumentIterator.new(name).each do |item,*|
      raise ArgumentError if raise_inside
      inner=Object.new
      events<<[:inner,item,inner]
    end
    outer=inner
    events<<[:outer,name,outer]
  end
  outer
end
events=[]
object=replay(:sample,events)
raise unless events.map(&:first)==[:inner,:outer] && events.all? { |e| e.last.equal?(object) } && object
raise unless replay({},[]).nil?
events=[]
last=replay({a:1,b:2},events)
raise unless events.size==4 && last.equal?(events.last.last) && !last.equal?(events.first.last)
begin
  replay(:sample,[],raise_inside:true)
  raise "unexpected return"
rescue ArgumentError
end
puts "single yield, no yield, last write, exceptional exit OK"
