require_relative "fixtures"
require "steep"

def checker(path,blob)
  src = File.binread(path)
  raise unless Digest::SHA1.hexdigest("blob #{src.bytesize}\0#{src}").start_with?(blob)
  m = Module.new
  m.module_eval(src)
  m::Sigfactory::ReceiverPaths
end
GUARDS = [checker("tmp/late/b0.rb","3efa4459"),checker("tmp/late/receiver_paths.rb","ebfb60ac")]
def guarded(src)
  root = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("late.rb",1,source:src))
  parents = {}.compare_by_identity
  work = [root]
  sink = nil
  work.each do |n|
    sink = n.children.last if n.type == :send && n.children[1] == :consume
    n.children.grep(Parser::AST::Node).each { |x| parents[x] = n; work << x }
  end
  GUARDS.map { |g| g.new(parents,->(n){ n.type == :send && n.children[1] == :new }).lost?(sink) }
end

return unless $PROGRAM_NAME == __FILE__
facts = Late::REQUIRED + [Late::FORWARD]
["each","try!(:each)"].each do |call|
  totals = Hash.new(0)
  corpus(call).each_with_index do |src,i|
    totals[guarded(src)] += 1
    Late::HOSTS.each_key do |kind|
      receiver = Late.host(kind)
      proof = Late.check(src,receiver,facts:)
      actual = exercise(src,receiver)
      safe = !actual.empty? && actual.all?(:ticket)
      raise [i,proof,actual].inspect unless proof[:keep] == safe
      raise if Late.check(src,receiver)[:keep]
      proof.fetch(:required).each { |key| raise if Late.check(src,receiver,facts:facts-[key])[:keep] }
      totals[kind] += 1 if proof[:keep]
      puts JSON.generate(proof.merge(i:,actual:))
    end
  end
  warn [call,totals].inspect
  raise unless totals[:immediate] == 34 && totals[:discard] == 48
end
later = "def run(other); other.each { nil }; a=[Ticket.new]; other.fire; a.each { |x| consume(x) }; end"
raise unless exercise(later,Late.host(:both)).include?(:outside) && !Late.check(later,Late.host(:both),facts:)[:keep]
