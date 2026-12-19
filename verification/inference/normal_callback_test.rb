# frozen_string_literal: true
require_relative "normal_callback"
require_relative "normal_fixture"

def analyze(text,entry,writer,owner)
  digest = Digest::SHA256.hexdigest(text)
  _,sites = fixture(text,writer)
  field = NormalField.solve(text,writer,sites,standard_api,digest:,closed:true)
  edge = {entry:,before:writer,owner:,digest:,macro: :before_processing,mandatory:true,
    same_receiver:true,complete:true,preserves:true,
    dependencies:["ordinary process callbacks, no skip or reentry, same instance",
      "all receiver effects preserve field through these reads, including dynamic calls"]}
  %i[mandatory same_receiver complete preserves].each do |key|
    raise if NormalCallback.project(text,field,edge.merge(key=>false))
  end
  NormalCallback.project(text,field,edge)
end
src = <<~CODE
  class Pipeline
    before_processing :prepare
    def prepare
      x = if ready
        data.to_s
      else
        other.to_s
      end
      @memo = clean(x)
    end
    def clean(x) = x.strip
    def handle = @memo
  end
CODE
args = [:handle,:prepare,"Pipeline"]
raise unless analyze(src,*args)
["return if ready; ready"].each do |guard|
  changed = src.sub("if ready","if (#{guard})")
  raise unless Prism.parse(changed).success?
  raise if analyze(changed,*args)
end
raise if analyze(src.sub("before_processing :prepare","before_processing :prepare, if: :active?"),*args)
raise if analyze(src.sub("def handle","skip_callback :process; def handle"),*args)
ARGV.each do |file|
  proof = analyze(File.read(file),:process,:required_info,"InboxMailbox")
  raise unless proof[:via_callback].values == ["::String"] && proof[:direct].values == ["::String | nil"]
  p proof.slice(:direct,:via_callback,:verified)
end
