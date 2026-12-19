require "action_controller"
require "json"
require "digest"
require "prism"

module PermitLate
  module_function
  # Trusted extractor output from 1523 8c31e90d. Pin the full fixture,
  # not just the Ruby digest: a missing step must never count as coverage.
  RAW = File.binread("tmp/late/permit.json")
  raise unless Digest::SHA256.hexdigest(RAW) == "61145305d7bca6cbdcf5b9bea68a33075b430e2374f77ad4cd632ab76af418e2"
  FIX = JSON.parse(RAW)
  raise unless Digest::SHA256.hexdigest(FIX.fetch("source")) == FIX.fetch("sha256")
  GIVEN = %w[api_contracts actual_receivers stable_dispatch no_refinements no_hidden_writes].freeze

  def source(first,mode,last,timing)
    closure = mode == :bound ? "slot.method(:install)" : "->(v) { slot.install(v) }"
    fire = "saved.call(external)"
    reset = "owner.install({x: 1})"
    tail = {none:"nil",fire:,repair:"#{fire}; #{reset}",late:"#{fire}; #{reset}; #{fire}"}[timing]
    "def route(left, right, external); left.unknown_write { |owner| slot = #{first}; saved = #{closure}; slot = #{last}; #{tail} }; end"
  end

  def plan(src)
    tree = Prism.parse(src)
    return unless tree.success?
    d = tree.value.statements.body.first
    return unless Prism::DefNode === d && Prism::StatementsNode === d.body
    call = d.body.body.first
    return unless Prism::CallNode === call && Prism::BlockNode === call.block && Prism::StatementsNode === call.block.body
    first,save,last,*tail = call.block.body.body
    return unless [first,save,last].all? { Prism::LocalVariableWriteNode === _1 }
    names = [first,last].map { |n| n.value.name if Prism::LocalVariableReadNode === n.value }
    return unless (names - [:owner,:right]).empty?
    mode = Prism::LambdaNode === save.value ? :cell : :bound
    timing = [:none,:fire,:repair,:late].find { |t| source(names.first,mode,names.last,t) == src }
    return unless timing
    [names,mode,tail.map { |n| [n.location.start_offset,n.slice] }]
  end

  def check(src,index,relations:[],facts:[])
    r = FIX.fetch("routes").fetch(index)
    gaps = GIVEN - facts
    gaps << "links" unless r["steps"].size == 5 && r["steps"].all? { _1["same"] == true }
    gaps << "entry" unless r["entry"] == "unknown_write" && r["events"] == ["literal","callback"]
    op = plan(src)
    gaps << "unknown_callback" unless op
    gaps << "identity" if relations.empty? || !(relations-[:same,:distinct]).empty?
    paths = []
    if gaps.empty?
      names,mode,ops = op
      relations.each do |relation|
        map = {owner:0,right:relation == :same ? 0 : 1}
        target = map.fetch(mode == :bound ? names.first : names.last)
        state = :literal
        events = [[:install,0,state]]
        ops.each do |offset,code|
          case code
          when "saved.call(external)"
            state = :unknown if target.zero?
            events << [:fire,target,offset,state]
          when "owner.install({x: 1})"
            state = :literal
            events << [:repair,0,offset,state]
          when "nil" then next
          else raise
          end
        end
        gaps << "foreign" unless state == :literal
        paths << [relation,events]
      end
    end
    {fixture:FIX["sha256"],caller:Digest::SHA256.hexdigest(src),index:,paths:,facts:,gaps:gaps.uniq,
     conditional_slot:gaps.empty?,accepted:false}
  end
end

return unless $PROGRAM_NAME == __FILE__
module PermitPaths; module Sandbox; end; end
space = PermitPaths::Sandbox
space.module_eval(PermitLate::FIX.fetch("source"))
klass = space::PermitPathController
foreign = Object.new
def foreign.permit(*) = :collision
counts = Hash.new(0)
[:owner,:right].product([:bound,:cell],[:owner,:right],[:none,:fire,:repair,:late]).each do |args|
  src = PermitLate.source(*args)
  runner = Class.new { class_eval(src) }.new
  actual = [:same,:distinct].map do |relation|
    left = klass.new
    right = relation == :same ? left : klass.new
    value = runner.route(left,right,foreign)
    ok = value.is_a?(ActionController::Parameters) && value.permitted? && value[:x] == 1
    raise unless ok || value == :collision
    proof = PermitLate.check(src,2,relations:[relation],facts:PermitLate::GIVEN)
    raise [args,proof].inspect unless proof[:conditional_slot] == ok
    counts[[relation,args.last]] += 1 if ok
    puts JSON.generate(proof)
    ok
  end
  both = PermitLate.check(src,2,relations:[:same,:distinct],facts:PermitLate::GIVEN)
  raise unless both[:conditional_slot] == actual.all?
  counts[:both] += 1 if actual.all?
  (0...15).each do |i|
    next if i == 2
    raise if PermitLate.check(src,i,relations:[:distinct],facts:PermitLate::GIVEN)[:conditional_slot]
  end
  PermitLate::GIVEN.each do |key|
    raise if PermitLate.check(src,2,relations:[:distinct],facts:PermitLate::GIVEN-[key])[:conditional_slot]
  end
  tampered = src.sub("slot = ", "binding; slot = ")
  raise if PermitLate.check(tampered,2,relations:[:distinct],facts:PermitLate::GIVEN)[:conditional_slot]
end
warn counts.inspect
