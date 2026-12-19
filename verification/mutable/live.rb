# frozen_string_literal: true

# Concatenate prior_inputs.rb and this file for the standalone MRI run.
require_relative "prior_inputs" unless defined?(CASES)
require "digest"

class Live
  class ParcelTicket; end
  def register(cb) = @cb = cb
  def fire
    @fires += 1
    @count.times { @cb.call(:foreign) } if @fires == @which
  end
  def late
    @later.times { @cb.call(:foreign) }
  end
  def step
    throw :cut, :limit if (@steps += 1) > 20
  end
  def consume(x)
    @seen << (ParcelTicket === x ? :token : x)
  end
  def test(which, count, later)
    @fires = @steps = 0
    @which, @count, @later = which, count, later
    @seen = []
    catch(:cut) { run(:foreign); @seen }
  end
end

# Traverse exactly the original first loop with a twenty-yield budget.
# The read loop is finite and uninstrumented. It must expose the entire
# tail even when a callback has just appended a hundred elements.
mode = ["a.method(:<<)", "b.method(:<<)", "->(v) { b << v }"]
schedules = [[1,0],[1,1],[2,1],[1,101]]
widths = ARGV.empty? ? nil : File.readlines(ARGV.fetch(0), chomp: true)
apart = {}
if widths
  raise "inventory" unless widths.size == 1728
  File.foreach(ARGV.fetch(1)) do |line|
    next unless line.start_with?("apart ")
    _,index,record = line.strip.split(" ",3)
    raise "wrong graph" unless widths.fetch(Integer(index)) == record
    apart[Integer(index)] = true
  end
end
counts = Hash.new(0)
digest = Digest::SHA256.new
CASES.each_with_index do |code,i|
  mode.each_with_index do |cb,k|
    prefix, read = code.split("}; ")
    receiver = read.split(".").first
    body = prefix.sub("b=[ParcelTicket.new]; ", "b=[ParcelTicket.new]; register(#{cb}); ")
                 .sub(/b = [ab]/,'fire; \0; fire').sub("{ |x|", "{ |x| step;") + "}; "
    Live.class_eval("def run(other); #{body}#{read}; end")
    index = i*3+k
    controls = schedules.map { |at,n| Live.new.test(at,n,0) }
    [1,3,20,100,:replace].each do |width|
      write = width == :replace ? "#{receiver}.replace([ParcelTicket.new])" : "#{receiver}[0,#{width}]=[ParcelTicket.new]"
      src = "def run(other); #{body}#{write}; late; #{read}; end"
      Live.class_eval(src)
      schedules.each_with_index do |(at,n),j|
        before = controls[j]
        normal = Live.new.test(at,n,0)
        again = Live.new.test(at,n,1)
        digest << [i,k,width,at,n,normal,again].inspect << "\n"
        if before == :limit
          raise "cut lost" unless normal == :limit && again == :limit
          counts[[width,:cut]] += 1
          next
        end
        copy = before.dup
        copy[0,width == :replace ? copy.length : width] = [:token]
        raise "copy disagreement" unless normal == copy
        # At least one iteration occurs, so b has its final binding.
        local_b = code[/b = ([ab])/,1]
        target = ["a","b",local_b].fetch(k)
        reaches = (receiver == "a" ? "a" : local_b) == target
        raise "late mismatch" unless again == (reaches ? normal + [:foreign] : normal)
        safe = normal.all?(:token)
        retained = again.all?(:token)
        if widths && widths[index] != "cut"
          # A zero-or-more post-write poll includes no delivery.
          raise "disjointness" unless !reaches == !!apart[index]
          need = widths[index].split.first
          accepted = width == :replace || (need != "replace" && Integer(need) <= width)
          raise "prefix decision" if accepted && !safe
          raise "late decision" if accepted && apart[index] && !retained
        end
        counts[[width, safe, retained]] += 1
        counts[:wide] += 1 if width == 100 && j == 3 && !safe
      end
    end
  end
end
raise "inventory" unless CASES.size == 576
puts RUBY_DESCRIPTION
puts counts.inspect
puts digest.hexdigest

if widths
  warn "disjoint exits: #{apart.keys.map { |i| widths[i].split.first }.tally}"
end
