# frozen_string_literal: true
require "active_support"
require "action_mailbox/callbacks"
require "tmpdir"
require_relative "callback_witness"
require_relative "normal_fixture"

src = <<~CODE
  class LiveField
    include ActionMailbox::Callbacks
    before_processing :prepare
    def prepare
      text = if true
        " hello ".to_s
      else
        "".to_s
      end
      @memo = clean(text)
    end
    def clean(x) = x.strip
    def process = @memo
    def finished_processing? = false
    def receive
      run_callbacks(:process) { process }
    end
  end
CODE
Dir.mktmpdir do |dir|
  path = File.join(dir,"live_field.rb")
  File.write(path,src)
  load path
  digest = Digest::SHA256.hexdigest(src)
  _,sites = fixture(src,:prepare)
  field = NormalField.solve(src,:prepare,sites,standard_api,digest:,closed:true)
  build = -> { CallbackWitness.new(LiveField,path,boot:"a",before: :prepare,entry: :process,macro: :before_processing) }
  effects = {boot:"a",digest:,preserves:true,dependencies:["ordinary strip and no foreign writes"]}
  project = ->(w) { w.project(field,boot:"a",effects:) }
  live = build.call
  proof = project.call(live)
  raise unless proof && proof[:direct].values == ["::String | nil"] && proof[:via_callback].values == ["::String"]
  raise unless LiveField.new.process.nil? && LiveField.new.receive == "hello"
  raise if live.project(field,boot:"b",effects:effects.merge(boot:"b"))
  raise if live.project(field,boot:"a",effects:effects.merge(preserves:false))
  LiveField.skip_callback :process,:before,:prepare
  raise if project.call(live) || project.call(build.call) || LiveField.new.receive
  LiveField.before_processing :prepare, if: -> { false }
  raise if project.call(build.call) || LiveField.new.receive
  LiveField.skip_callback :process,:before,:prepare
  LiveField.before_processing :prepare
  raise if project.call(live)
  fresh = build.call
  raise unless project.call(fresh)
  LiveField.define_method(:clean) { |x| 7 }
  raise if project.call(fresh) || project.call(build.call)
  raise unless LiveField.new.receive == 7
  Object.send(:remove_const,:LiveField)
  load path
  current = build.call
  raise unless project.call(current)
  Object.send(:remove_const,:LiveField)
  load path
  raise if project.call(current)
  p proof.slice(:direct,:via_callback,:verified)
end
