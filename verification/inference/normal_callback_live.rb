# frozen_string_literal: true
require "active_support"
require "action_mailbox/callbacks"
require "json"
require "digest"

class CallbackProbe
  include ActionMailbox::Callbacks
  before_processing :prepare
  attr_reader :events

  def initialize(mode)
    @mode = mode
    @events = []
  end

  def finished_processing?
    @mode == :halt
  end

  def prepare
    @events << :prepare
    return if @mode == :early
    raise ArgumentError if @mode == :exception
    @memo = "value"
  end

  def process
    @events << :process
    @memo
  end

  def receive
    run_callbacks(:process) { process }
  end
end

class ConditionalProbe < CallbackProbe
  skip_callback :process, :before, :prepare
end

class MutatingProbe < CallbackProbe
  before_processing :clear
  def clear
    @events << :clear
    @memo = nil
  end
end

cases = [
  [CallbackProbe,:direct,:process,[:process],nil],
  [CallbackProbe,:normal,:receive,[:prepare,:process],String],
  [CallbackProbe,:early,:receive,[:prepare,:process],nil],
  [CallbackProbe,:halt,:receive,[:prepare],FalseClass],
  [CallbackProbe,:exception,:receive,[:prepare],ArgumentError],
  [ConditionalProbe,:normal,:receive,[:process],nil],
  [MutatingProbe,:normal,:receive,[:prepare,:clear,:process],nil]
]
cases.each do |klass,mode,entry,trace,expected|
  probe = klass.new(mode)
  begin
    value = probe.public_send(entry)
  rescue ArgumentError => e
    raise unless mode == :exception
    value = e
  end
  raise [klass,mode,probe.events,value].inspect unless probe.events == trace && value.class == (expected || NilClass)
  puts JSON.generate(owner:klass.name,mode:,entry:,events:probe.events,result:value.class.name,
    callbacks:klass._process_callbacks.map { |c| [c.kind,c.filter] })
end
path,_ = ActionMailbox::Callbacks::TERMINATOR.source_location
puts JSON.generate(callbacks_sha256:Digest::SHA256.file(path).hexdigest)
