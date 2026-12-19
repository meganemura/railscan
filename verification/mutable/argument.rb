# frozen_string_literal: true

require "digest"
require "steep"
peer = File.expand_path(ARGV.fetch(0))
raise "wrong peer" unless Digest::SHA256.file(peer).hexdigest == "1c4042f82cbd2d716c4b6164093e02ec870b830f882b27cf716ce24ebb315cc0"
require peer

class Arguments
  class Ticket; end

  def deliver
    @held << :outside
  end

  def consume(x)
    @seen << (Ticket === x ? ".token" : ".external")
  end

  def observe
    @seen = []
    run(:outside)
    @seen
  end
end

def peer_keeps(source)
  root = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("argument.rb", 1, source: source))
  parents = {}.compare_by_identity
  todo = [root]
  sink = nil
  todo.each do |node|
    sink = node.children.last if node.type == :send && node.children[1] == :consume
    node.children.grep(Parser::AST::Node).each { |child| parents[child] = node; todo << child }
  end
  raise "no read" unless sink
  known = ->(n) { n.type == :send && n.children[1] == :new }
  !Sigfactory::ReceiverPaths.new(parents, known).lost?(sink)
end

puts "import Reentry\nopen Mutable Observer"
counts = Hash.new(0)
examples = []
[false,true].product([false,true], [0,1,2], [:direct,:field], [1,2,:replace], [false,true]).each do |held, rebind, n, channel, width, late|
  next if channel == :direct && held
  setup = "a=[Ticket.new]; b=a; "
  setup += "@held=#{held ? 'b' : '[]'}; " if channel == :field
  setup += "b=[]; " if rebind
  fire = channel == :field ? "deliver" : "b << other"
  rhs = "[(#{(fire + '; ') * n}Ticket.new)]"
  edit = width == :replace ? "a.replace(#{rhs})" : "a[0,#{width}]=#{rhs}"
  source = "def run(other); #{setup}#{edit}; #{late ? fire + ';' : ''} a.each { |x| consume(x) }; end"
  Arguments.class_eval(source)
  seen = Arguments.new.observe
  kept = peer_keeps(source)
  counts[[kept, seen.all?(".token")]] += 1
  examples << source if kept && seen.include?(".external")
  reaches = channel == :field ? held : !rebind
  op = width == :replace ? ".replace [.fresh true]" : ".splice 0 #{width} [.fresh true]"
  edits = Array.new(reaches ? n : 0, ".push .outside") + [op]
  edits << ".push .outside" if late && reaches
  puts "example : batch [#{edits.join(',')}] [.token] = [#{seen.join(',')}] := by decide +kernel"
end
warn counts.inspect
warn examples.min_by(&:size) unless examples.empty?
