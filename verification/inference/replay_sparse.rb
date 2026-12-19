# frozen_string_literal: true
# Each invocation creates a new directory. No checker or product mutations.
require "json"
require "fileutils"
require "rbconfig"
require "digest"
require_relative "view_contract_probe"

def step(name,*args)
  system(RbConfig.ruby,File.join(__dir__,name+".rb"),*args,exception:true)
end

mode,out,full,*args = ARGV
raise "output already exists" if File.exist?(out)
boot = Digest::SHA256.file(File.join(full,"facts.json")).hexdigest
raise "different boot" unless boot == ViewContractProbe::BOOT
FileUtils.mkdir_p(out)
case mode
when "contracts"
  raise unless args.one?
  raise "unexpected variant" if ENV["CUSTOM"] || ENV["POSITIONAL_ONLY"]
  step("view_contract_probe",full,out+"/views")
  step("dml_contract_probe",full,args.first,out+"/rows")
  a,b = %w[views rows].map { JSON.parse(File.read("#{out}/#{_1}.json")) }
  raise unless a["boot"]==boot && b["boot"]==boot
  File.write(out+"/patch.json",JSON.generate(a.merge("dml"=>b)))
  FileUtils.mkdir_p(out+"/patch")
  %w[views rows].each { FileUtils.cp_r("#{out}/#{_1}/.",out+"/patch") }
when "propagate"
  raise unless args.size==4
  base,root,scarp,steep = args
  sig = File.join(root,"sig/sigfactory")
  expected = {}
  [full+"/sig/sigfactory",base+"/patch"].each do |dir|
    Dir.glob("**/*.rbs",base:dir).each { |p| expected[p]=Digest::SHA256.file(File.join(dir,p)).hexdigest }
  end
  actual = Dir.glob("**/*.rbs",base:sig).to_h { |p| [p,Digest::SHA256.file(File.join(sig,p)).hexdigest] }
  raise "different checker signatures" unless actual==expected
  step("call_alignment",root,scarp,steep,out+"/pairs.json")
  step("affected_rows_exit",root,sig,base+"/patch.json",out+"/pairs.json",out+"/patch",full+"/facts.json")
else
  abort "expected contracts OUT FULL relation.rb or propagate OUT FULL CONTRACTS ROOT SCARP STEEP"
end
