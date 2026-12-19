require "digest"
source=File.read("#{ARGV.fetch(0)}/app/controllers/login_controller.rb")
raise unless Digest::SHA256.hexdigest(source)=="2742f2680b9df36d210e94ffff164b34dae860bff1664cf24192724bacc55a36"
class Entry205
  attr_writer :referer
  def request = Struct.new(:referer).new("url")
end
Entry205.class_eval(source.lines[30..33].join)
raise unless Entry205.new.index=="url"
entry=Entry205.new
entry.referer=[:prior]
raise unless entry.index==[:prior]
class Held205 < StandardError; end
class Failed205 < StandardError; end
def check(user,exception)
  raise exception unless user
  raise Held205
rescue Failed205
  :failed
rescue Held205
  user
end
raise unless check(nil,Failed205)==:failed && check(42,Failed205)==42
raise unless check(nil,Held205).nil?
puts "fresh/reused and isolated/overlapping rescue paths OK"
