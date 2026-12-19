# frozen_string_literal: true

require "digest"
trial, root = ARGV
src = File.binread(trial)
abort unless Digest::SHA1.hexdigest("blob #{src.bytesize}\0#{src}") == "96896798994be16492649214278c606644ff76d8"
ARGV.replace([root, "plain", "original"])
eval(src.split(/^class Runner$/).first, TOPLEVEL_BINDING, trial)

def snapshot
  [Domain._create_callbacks.map { |cb| [cb.kind,cb.filter] },
   Domain.method(:new),Domain.instance_method(:selector=),Domain.instance_method(:save!)]
end

baseline = snapshot
installed = 0
arg = String.new("github.com")
arg.define_singleton_method(:strip) do
  installed += 1
  cb = proc do |d|
    d.id = nil
    Domain.skip_callback(:create,:after,cb)
  end
  Domain.after_create(&cb)
  "github.com"
end
raise unless arg.instance_of?(String)
[false,true,false].each do |mutates|
  Domain.transaction do
    x = FactoryBot.create(:domain,:github_with_selector,selector: mutates ? arg : String.new(arg))
    raise unless x.instance_of?(Domain) && x.persisted? && x.id.nil? == mutates
    raise unless snapshot == baseline
    p [installed,x.class.name,x.persisted?,x.id.nil?]
    raise ActiveRecord::Rollback
  end
end
raise unless installed == 1
